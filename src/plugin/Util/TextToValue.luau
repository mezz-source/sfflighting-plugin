--!strict
--[[
    TextToValue
    Turns text typed into a property field back into a value of the field's
    type. The type is a typeof() name (see StorageTypes.ValidValueTypes).

        local ok, result = TextToValue.parse("1.5", "number")
        -- ok == true, result == 1.5
        local ok, result = TextToValue.parse("abc", "number")
        -- ok == false, result == "\"abc\" is not a number"

    Each supported type has one parser in PARSERS. Parsers read the layout
    FieldFactory.formatValue writes, so a value's text can be edited in
    place. They are lenient about separators: commas, spaces, braces,
    brackets and parentheses all split numbers, so "1, 2, 3", "1 2 3" and
    "(1, 2, 3)" read the same.

        Type            Text                                Notes
        string          anything                            kept as typed
        number          1.5
        boolean         true / false                        any case
        Vector2         x, y
        Vector3         x, y, z
        CFrame          x, y, z  (rx, ry, rz)               rotation in degrees, optional
        Color3          r, g, b  or  #rrggbb                0-255 per channel
        UDim            {scale, offset}
        UDim2           {xs, xo}, {ys, yo}
        Rect            minX, minY, maxX, maxY
        NumberRange     min, max  or  value
        BrickColor      name  or  number
        NumberSequence  t: v  t: v ...  or  value
        ColorSequence   t: [r, g, b]  t: [r, g, b] ...  or  r, g, b
        Font            Family, Weight, Style               weight / style optional
        Instance        game.Workspace.Part                 full name from game
]]

local TextToValue = {}

-- A parser returns (true, value) on success or (false, message) on failure.
-- `text` arrives already trimmed (except for strings).
type Parser = (text: string) -> (boolean, any)

-- One number in a list: a run of anything but whitespace, commas, braces,
-- parentheses and brackets.
local TOKEN_PATTERN = "[^%s,{}%(%)%[%]]+"
local FONT_FAMILY_PATH = "rbxasset://fonts/families/%s.json"
local BRICKCOLOR_PALETTE_SIZE = 128 -- BrickColor.palette accepts 0..127

local function trim(text: string): string
    return (string.match(text, "^%s*(.-)%s*$")) :: string
end

local function isFinite(n: number): boolean
    return n == n and n ~= math.huge and n ~= -math.huge
end

--[[
    Reads every number in `text` (see TOKEN_PATTERN). Returns the
    list, or nil and a message when a piece isn't a finite number.
]]
local function readNumbers(text: string): ({ number }?, string?)
    local numbers = {}
    for token in string.gmatch(text, TOKEN_PATTERN) do
        local n = tonumber(token)
        if n == nil or not isFinite(n) then
            return nil, `"{token}" is not a number`
        end
        table.insert(numbers, n)
    end
    return numbers, nil
end

--[[
    Reads exactly `count` numbers from `text` (or one of the counts in
    `count` when it's a list). `layout` describes the expected text for the
    error message.
]]
local function readExactly(text: string, count: number | { number }, layout: string): ({ number }?, string?)
    local numbers, message = readNumbers(text)
    if not numbers then
        return nil, message
    end
    local counts = if type(count) == "number" then { count } else count
    if not table.find(counts, #numbers) then
        return nil, `expected {layout}, got {#numbers} number{if #numbers == 1 then "" else "s"}`
    end
    return numbers, nil
end

-- Builds a Color3 from 0-255 channels, rejecting values outside that range.
local function color3FromChannels(r: number, g: number, b: number): (Color3?, string?)
    for _, channel in { r, g, b } do
        if channel < 0 or channel > 255 then
            return nil, `color channel {channel} is outside 0-255`
        end
    end
    return Color3.fromRGB(r, g, b), nil
end

local function parseColor3(text: string): (boolean, any)
    if string.sub(text, 1, 1) == "#" then
        local ok, color = pcall(Color3.fromHex, text)
        if ok then
            return true, color
        end
        return false, `"{text}" is not a hex color`
    end
    local n, message = readExactly(text, 3, "r, g, b")
    if not n then
        return false, message
    end
    local color, rangeMessage = color3FromChannels(n[1], n[2], n[3])
    if not color then
        return false, rangeMessage
    end
    return true, color
end

-- Finds an item of `enum` by name, ignoring case.
local function findEnumItem(enum: Enum, name: string): EnumItem?
    local lower = string.lower(name)
    for _, item in enum:GetEnumItems() do
        if string.lower(item.Name) == lower then
            return item
        end
    end
    return nil
end

-- Wraps a constructor that may error (sequences check their keypoints).
local function construct(constructor: (...any) -> any, ...: any): (boolean, any)
    local ok, result = pcall(constructor, ...)
    if ok then
        return true, result
    end
    -- Drop the "file:line:" prefix pcall adds to engine errors.
    local message = string.gsub(tostring(result), "^.-:%d+: ", "")
    return false, message
end

local PARSERS: { [string]: Parser } = {
    string = function(text: string)
        return true, text
    end,

    number = function(text: string)
        local n = tonumber(text)
        if n == nil then
            return false, `"{text}" is not a number`
        end
        if not isFinite(n) then
            return false, `"{text}" is not a finite number`
        end
        return true, n
    end,

    boolean = function(text: string)
        local lower = string.lower(text)
        if lower == "true" then return true, true end
        if lower == "false" then return true, false end
        return false, `"{text}" is not true or false`
    end,

    Vector2 = function(text: string)
        local n, message = readExactly(text, 2, "x, y")
        if not n then return false, message end
        return true, Vector2.new(n[1], n[2])
    end,

    Vector3 = function(text: string)
        local n, message = readExactly(text, 3, "x, y, z")
        if not n then return false, message end
        return true, Vector3.new(n[1], n[2], n[3])
    end,

    -- Position, then an optional orientation in degrees (the same order
    -- CFrame:ToOrientation returns, rebuilt with CFrame.fromOrientation).
    CFrame = function(text: string)
        local n, message = readExactly(text, { 3, 6 }, "x, y, z  (rx, ry, rz)")
        if not n then return false, message end
        local position = CFrame.new(n[1], n[2], n[3])
        if #n == 3 then
            return true, position
        end
        return true, position * CFrame.fromOrientation(math.rad(n[4]), math.rad(n[5]), math.rad(n[6]))
    end,

    Color3 = parseColor3,

    UDim = function(text: string)
        local n, message = readExactly(text, 2, "{scale, offset}")
        if not n then return false, message end
        return true, UDim.new(n[1], math.round(n[2]))
    end,

    UDim2 = function(text: string)
        local n, message = readExactly(text, 4, "{xScale, xOffset}, {yScale, yOffset}")
        if not n then return false, message end
        return true, UDim2.new(n[1], math.round(n[2]), n[3], math.round(n[4]))
    end,

    Rect = function(text: string)
        local n, message = readExactly(text, 4, "minX, minY, maxX, maxY")
        if not n then return false, message end
        return true, Rect.new(n[1], n[2], n[3], n[4])
    end,

    NumberRange = function(text: string)
        local n, message = readExactly(text, { 1, 2 }, "min, max")
        if not n then return false, message end
        local min, max = n[1], n[2] or n[1]
        if min > max then
            return false, `min {min} is greater than max {max}`
        end
        return true, NumberRange.new(min, max)
    end,

    -- A palette name ("Bright red", any case) or palette number. BrickColor.new
    -- falls back to grey for unknown input, so the result is checked.
    BrickColor = function(text: string)
        local number = tonumber(text)
        if number then
            local color = BrickColor.new(number)
            if color.Number ~= number then
                return false, `{text} is not a BrickColor number`
            end
            return true, color
        end
        -- BrickColor.new matches names exactly; check the palette for other casings.
        local lower = string.lower(text)
        for i = 0, BRICKCOLOR_PALETTE_SIZE - 1 do
            local color = BrickColor.palette(i)
            if string.lower(color.Name) == lower then
                return true, color
            end
        end
        -- The definitions type the name argument as a union of known names,
        -- so call it through a plain string signature.
        local newFromName = BrickColor.new :: (string) -> BrickColor
        local color = newFromName(text)
        if color.Name ~= text then
            return false, `"{text}" is not a BrickColor name`
        end
        return true, color
    end,

    -- "t: v" pairs. A single number makes a constant sequence.
    NumberSequence = function(text: string)
        local n, message = readNumbers((string.gsub(text, ":", " ")))
        if not n then return false, message end
        if #n == 1 then
            return true, NumberSequence.new(n[1])
        end
        if #n == 0 or #n % 2 ~= 0 then
            return false, "expected  time: value  pairs"
        end
        local keypoints = {}
        for i = 1, #n, 2 do
            table.insert(keypoints, NumberSequenceKeypoint.new(n[i], n[i + 1]))
        end
        return construct(NumberSequence.new, keypoints)
    end,

    -- "t: [r, g, b]" pairs. A single color makes a constant sequence.
    ColorSequence = function(text: string)
        if not string.find(text, ":") then
            local ok, color = parseColor3(text)
            if not ok then return false, color end
            return true, ColorSequence.new(color :: Color3)
        end
        local keypoints = {}
        for timeText, colorText in string.gmatch(text, "([^%s:%[%]]+)%s*:%s*%[([^%]]*)%]") do
            local time = tonumber(timeText)
            if time == nil or not isFinite(time) then
                return false, `"{timeText}" is not a time`
            end
            local ok, color = parseColor3(trim(colorText :: string))
            if not ok then return false, color end
            table.insert(keypoints, ColorSequenceKeypoint.new(time, color))
        end
        -- Anything left once the pairs are removed was not in the expected layout.
        local rest = string.gsub(text, "[^%s:%[%]]+%s*:%s*%[[^%]]*%]", "")
        if #keypoints == 0 or string.find(rest, "%S") then
            return false, "expected  time: [r, g, b]  pairs"
        end
        return construct(ColorSequence.new, keypoints)
    end,

    -- "Family, Weight, Style". The family is a name from
    -- rbxasset://fonts/families (as formatValue shows it) or a full asset id.
    Font = function(text: string)
        local parts = {}
        for part in string.gmatch(text, "[^,]+") do
            table.insert(parts, trim(part))
        end
        if #parts == 0 or #parts > 3 or parts[1] == "" then
            return false, "expected Family, Weight, Style"
        end

        local family = parts[1]
        if not string.find(family, "[/:]") then
            family = string.format(FONT_FAMILY_PATH, family)
        end

        local weight = Enum.FontWeight.Regular
        if parts[2] then
            local item = findEnumItem(Enum.FontWeight, parts[2])
            if not item then return false, `"{parts[2]}" is not a font weight` end
            weight = item :: any
        end

        local style = Enum.FontStyle.Normal
        if parts[3] then
            local item = findEnumItem(Enum.FontStyle, parts[3])
            if not item then return false, `"{parts[3]}" is not a font style` end
            style = item :: any
        end

        return construct(Font.new, family, weight, style)
    end,

    -- A full name as Instance:GetFullName writes it, starting at a service
    -- ("game." in front is optional). Names containing "." can't be reached.
    Instance = function(text: string)
        local path = string.gsub(text, "^game%.", "")
        local current: Instance = game
        for name in string.gmatch(path, "[^%.]+") do
            local child = current:FindFirstChild(name)
            if not child then
                return false, `"{current:GetFullName()}" has no child "{name}"`
            end
            current = child
        end
        if current == game then
            return false, "expected a path such as Workspace.Part"
        end
        return true, current
    end,
}

-- Whether text can be turned into a value of `valueType`.
function TextToValue.canParse(valueType: string): boolean
    return PARSERS[valueType] ~= nil
end

--[[
    Parses `text` as a `valueType` value. Returns (true, value) or
    (false, message). Strings keep their text untrimmed; every other type
    ignores surrounding whitespace.
]]
function TextToValue.parse(text: string, valueType: string): (boolean, any)
    local parser = PARSERS[valueType]
    if not parser then
        return false, `Editing {valueType} values is not supported yet`
    end
    return parser(if valueType == "string" then text else trim(text))
end

return TextToValue
