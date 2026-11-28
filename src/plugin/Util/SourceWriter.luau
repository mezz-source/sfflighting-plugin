--[[
    SourceWriter

    Serializes Luau tables into ModuleScript source, so requiring the module
    returns the data directly:

        return {
            Brightness = 2,
            Ambient = Color3.new(0.5, 0.5, 0.5),
        }

    Supported values: nil-free tables (nested), string, number, boolean,
    EnumItem, and the attribute datatypes Vector2, Vector3, CFrame, Color3,
    BrickColor, UDim, UDim2, NumberRange, NumberSequence, ColorSequence,
    Rect and Font. Instances, functions and cyclic tables raise an error.

    Output is deterministic: keys are sorted, so saving the same data twice
    produces identical source (clean diffs, no needless edits).
]]

local ScriptEditorService = game:GetService("ScriptEditorService")

local INDENT = "    "

local KEYWORDS = {
    ["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true,
    ["elseif"] = true, ["end"] = true, ["false"] = true, ["for"] = true,
    ["function"] = true, ["if"] = true, ["in"] = true, ["local"] = true,
    ["nil"] = true, ["not"] = true, ["or"] = true, ["repeat"] = true,
    ["return"] = true, ["then"] = true, ["true"] = true, ["until"] = true,
    ["while"] = true,
}

local SourceWriter = {}

-- Numbers -------------------------------------------------------------------

-- Plain Luau numbers: tostring already gives the shortest round-trip form.
local function formatNumber(n: number): string
    if n ~= n then
        return "0/0"
    elseif n == math.huge then
        return "math.huge"
    elseif n == -math.huge then
        return "-math.huge"
    end
    return tostring(n)
end

-- Datatype components are stored as float32, so reading them back gives
-- values like 0.20000000298023224. Print the shortest decimal that still
-- maps to the same float32; fall back to the exact double otherwise.
local function formatComponent(n: number): string
    if n ~= n or n == math.huge or n == -math.huge then
        return formatNumber(n)
    end
    local plain = formatNumber(n)
    for precision = 1, 9 do
        local text = string.format(`%.{precision}g`, n)
        local parsed = tonumber(text) :: number
        if string.unpack("<f", string.pack("<f", parsed)) == n then
            -- prefer "10" over "1e+01" when it's no longer
            return if #plain <= #text then plain else text
        end
    end
    return plain
end

local function components(...: number): string
    local parts = table.create(select("#", ...))
    for i, n in { ... } do
        parts[i] = formatComponent(n)
    end
    return table.concat(parts, ", ")
end

-- Strings -------------------------------------------------------------------

-- %q writes newlines as a backslash + real line break; use \n / \r escapes
-- instead so every string stays on one line.
local function quote(text: string): string
    local quoted = string.format("%q", text)
    quoted = string.gsub(quoted, "\\\n", "\\n")
    quoted = string.gsub(quoted, "\r", "\\r")
    return quoted
end

-- Datatypes -----------------------------------------------------------------

local function formatColor3(c: Color3): string
    return `Color3.new({components(c.R, c.G, c.B)})`
end

local datatypeWriters: { [string]: (any) -> string } = {
    Vector2 = function(v: Vector2)
        return `Vector2.new({components(v.X, v.Y)})`
    end,
    Vector3 = function(v: Vector3)
        return `Vector3.new({components(v.X, v.Y, v.Z)})`
    end,
    CFrame = function(cf: CFrame)
        return `CFrame.new({components(cf:GetComponents())})`
    end,
    Color3 = formatColor3,
    BrickColor = function(bc: BrickColor)
        return `BrickColor.new({bc.Number})`
    end,
    UDim = function(u: UDim)
        return `UDim.new({formatComponent(u.Scale)}, {u.Offset})`
    end,
    UDim2 = function(u: UDim2)
        return `UDim2.new({formatComponent(u.X.Scale)}, {u.X.Offset}, {formatComponent(u.Y.Scale)}, {u.Y.Offset})`
    end,
    NumberRange = function(r: NumberRange)
        return `NumberRange.new({components(r.Min, r.Max)})`
    end,
    Rect = function(r: Rect)
        return `Rect.new({components(r.Min.X, r.Min.Y, r.Max.X, r.Max.Y)})`
    end,
    NumberSequence = function(seq: NumberSequence)
        local points = {}
        for i, kp in seq.Keypoints do
            points[i] = `NumberSequenceKeypoint.new({components(kp.Time, kp.Value, kp.Envelope)})`
        end
        return `NumberSequence.new(\{ {table.concat(points, ", ")} \})`
    end,
    ColorSequence = function(seq: ColorSequence)
        local points = {}
        for i, kp in seq.Keypoints do
            points[i] = `ColorSequenceKeypoint.new({formatComponent(kp.Time)}, {formatColor3(kp.Value)})`
        end
        return `ColorSequence.new(\{ {table.concat(points, ", ")} \})`
    end,
    Font = function(f: Font)
        return `Font.new({quote(f.Family)}, {tostring(f.Weight)}, {tostring(f.Style)})`
    end,
    EnumItem = function(e: EnumItem)
        return tostring(e) -- "Enum.FontWeight.Bold"
    end,
}

-- Tables --------------------------------------------------------------------

local function isIdentifier(key: string): boolean
    return string.match(key, "^[%a_][%w_]*$") ~= nil and not KEYWORDS[key]
end

-- True when the table's keys are exactly 1..n.
local function isArray(t: { [any]: any }): boolean
    local count = 0
    for _ in t do
        count += 1
    end
    for i = 1, count do
        if t[i] == nil then
            return false
        end
    end
    return true
end

local KEY_TYPE_ORDER = { number = 1, boolean = 2, string = 3 }

local function compareKeys(a: any, b: any): boolean
    local ta, tb = type(a), type(b)
    if ta ~= tb then
        return (KEY_TYPE_ORDER[ta] or 99) < (KEY_TYPE_ORDER[tb] or 99)
    end
    if ta == "boolean" then
        return (not a) and b -- false before true
    end
    return a < b
end

local serializeValue: (value: any, depth: number, seen: { [any]: boolean }, path: string) -> string

local function serializeKey(key: any, path: string): string
    local keyType = typeof(key)
    if keyType == "string" then
        return if isIdentifier(key) then key else `[{quote(key)}]`
    elseif keyType == "number" then
        return `[{formatNumber(key)}]`
    elseif keyType == "boolean" then
        return `[{tostring(key)}]`
    end
    error(`SourceWriter: unsupported key type "{keyType}" at {path}`, 0)
end

local function serializeTable(t: { [any]: any }, depth: number, seen: { [any]: boolean }, path: string): string
    if seen[t] then
        error(`SourceWriter: cyclic table at {path}`, 0)
    end
    if next(t) == nil then
        return "{}"
    end
    seen[t] = true

    local inner = string.rep(INDENT, depth + 1)
    local outer = string.rep(INDENT, depth)
    local lines = {}

    if isArray(t) then
        for i, v in ipairs(t) do
            table.insert(lines, `{inner}{serializeValue(v, depth + 1, seen, `{path}[{i}]`)},`)
        end
    else
        local keys = {}
        for k in t do
            table.insert(keys, k)
        end
        table.sort(keys, compareKeys)

        for _, k in keys do
            local childPath = `{path}.{tostring(k)}`
            local keyText = serializeKey(k, childPath)
            table.insert(lines, `{inner}{keyText} = {serializeValue(t[k], depth + 1, seen, childPath)},`)
        end
    end

    seen[t] = nil
    return `\{\n{table.concat(lines, "\n")}\n{outer}\}`
end

serializeValue = function(value: any, depth: number, seen: { [any]: boolean }, path: string): string
    local valueType = typeof(value)

    if valueType == "table" then
        return serializeTable(value, depth, seen, path)
    elseif valueType == "string" then
        return quote(value)
    elseif valueType == "number" then
        return formatNumber(value)
    elseif valueType == "boolean" then
        return tostring(value)
    end

    local writer = datatypeWriters[valueType]
    if writer then
        return writer(value)
    end

    error(`SourceWriter: cannot serialize {valueType} at {path}`, 0)
end

-- Public API ----------------------------------------------------------------

-- Serializes a single value into a Luau expression.
function SourceWriter.serialize(value: any): string
    return serializeValue(value, 0, {}, "root")
end

-- Builds full module source: `return { ... }`.
function SourceWriter.toSource(data: { [any]: any }): string
    assert(type(data) == "table", "SourceWriter.toSource expects a table")
    return `return {SourceWriter.serialize(data)}\n`
end

-- Sets a script's source. Scripts open in the editor go through
-- ScriptEditorService so the open document (and Team Create drafts)
-- doesn't overwrite the change.
function SourceWriter.setSource(module: ModuleScript, source: string)
    if ScriptEditorService:FindScriptDocument(module) then
        ScriptEditorService:UpdateSourceAsync(module, function()
            return source
        end)
    else
        module.Source = source
    end
end

-- Writes `data` into the ModuleScript `name` under `parent`, creating it if
-- needed. Serializes first, so a bad value never leaves a broken file behind.
-- Errors on unsupported values.
function SourceWriter.writeModule(parent: Instance, name: string, data: { [any]: any }, existing: ModuleScript?): ModuleScript
    local source = SourceWriter.toSource(data)

    if existing then
        SourceWriter.setSource(existing, source)
        return existing
    end

    local module = Instance.new("ModuleScript")
    module.Name = name
    module.Source = source
    module.Parent = parent
    return module
end

return SourceWriter
