--!strict
--[[
    FieldFactory
    Builds property list rows from data:

        Value Name                  |   Value

    Every row splits at the centre: names sit in the left half, values in the
    right half. Both columns start and end at the same x on every row, and
    text that reaches the centre (or the right edge) is truncated. Values are
    turned into text from their type (see formatValue).

    The value cell is an editable TextBox. Visuals only: the owner connects
    ValueBox.FocusLost, parses the text and calls setValue with the result
    (or with the old value to put the text back).
]]

local Builder = require(script.Parent.Builder)

local FieldFactory = {}

export type FieldInfo = {
    Name: string,
    Value: any, -- an attribute value (StorageTypes.ValidValueTypes) or nil
}

export type FieldRow = {
    Instance: Frame,
    NameLabel: TextLabel,
    ValueBox: TextBox,
}

local ROW_HEIGHT = 22
local CELL_PADDING = 6 -- gap between a column's text and its edges / the divider
local DIVIDER_WIDTH = 1
local NUMBER_DECIMALS = 3
local EMPTY_TEXT = "-" -- shown for nil values

------------------------------------------------------------------------------
-- Value formatting
------------------------------------------------------------------------------

-- Up to NUMBER_DECIMALS decimals, trailing zeros dropped (1.500 -> 1.5, 2.000 -> 2).
local function formatNumber(n: number): string
    if n == math.floor(n) and math.abs(n) < 1e15 then
        return string.format("%d", n)
    end
    local text = string.format("%." .. NUMBER_DECIMALS .. "f", n)
    text = string.gsub(text, "0+$", "")
    text = string.gsub(text, "%.$", "")
    return text
end

local function joinNumbers(...: number): string
    local parts = {}
    for i, n in { ... } do
        parts[i] = formatNumber(n)
    end
    return table.concat(parts, ", ")
end

local function formatColor(c: Color3): string
    return string.format("%d, %d, %d", math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255))
end

local function formatUDim(u: UDim): string
    return string.format("{%s, %s}", formatNumber(u.Scale), formatNumber(u.Offset))
end

-- Formatters by typeof(value).
local FORMATTERS: { [string]: (any) -> string } = {
    string = function(s: string) return s end,
    number = formatNumber,
    boolean = function(b: boolean) return if b then "true" else "false" end,
    Color3 = formatColor,
    Vector2 = function(v: Vector2) return joinNumbers(v.X, v.Y) end,
    Vector3 = function(v: Vector3) return joinNumbers(v.X, v.Y, v.Z) end,
    CFrame = function(cf: CFrame)
        local p = cf.Position
        local rx, ry, rz = cf:ToOrientation()
        return string.format("%s  (%s)", joinNumbers(p.X, p.Y, p.Z),
            joinNumbers(math.deg(rx), math.deg(ry), math.deg(rz)))
    end,
    UDim = formatUDim,
    UDim2 = function(u: UDim2) return formatUDim(u.X) .. ", " .. formatUDim(u.Y) end,
    BrickColor = function(b: BrickColor) return b.Name end,
    NumberRange = function(r: NumberRange) return joinNumbers(r.Min, r.Max) end,
    Rect = function(r: Rect) return joinNumbers(r.Min.X, r.Min.Y, r.Max.X, r.Max.Y) end,
    NumberSequence = function(s: NumberSequence)
        local parts = {}
        for i, k in s.Keypoints do
            parts[i] = formatNumber(k.Time) .. ": " .. formatNumber(k.Value)
        end
        return table.concat(parts, "  ")
    end,
    ColorSequence = function(s: ColorSequence)
        local parts = {}
        for i, k in s.Keypoints do
            parts[i] = formatNumber(k.Time) .. ": [" .. formatColor(k.Value) .. "]"
        end
        return table.concat(parts, "  ")
    end,
    Font = function(f: Font)
        local family = string.match(f.Family, "([^/]+)%.json$") or f.Family
        return string.format("%s, %s, %s", family, f.Weight.Name, f.Style.Name)
    end,
    Instance = function(i: Instance) return i:GetFullName() end,
}

-- Returns the display text for a field value.
function FieldFactory.formatValue(value: any): string
    if value == nil then
        return EMPTY_TEXT
    end
    local formatter = FORMATTERS[typeof(value)]
    return if formatter then formatter(value) else tostring(value)
end

------------------------------------------------------------------------------
-- Rows
------------------------------------------------------------------------------

-- Props for a cell filling one half of the row (`half` = 0 for left, 0.5 for right).
local function cellProps(name: string, half: number, text: string): { [string]: any }
    return {
        Name = name,
        Text = text,
        Position = UDim2.new(half, CELL_PADDING, 0, 0),
        Size = UDim2.new(0.5, -CELL_PADDING * 2, 1, 0),
    }
end

local function valueTextColor(value: any): any
    return if value == nil then Builder.Theme.Colors.DimmedText else Builder.Theme.Colors.Text
end

-- Builds one row for `field`. `index` sets its LayoutOrder in the list.
function FieldFactory.new(field: FieldInfo, index: number): FieldRow
    local nameLabel = Builder.TextLabel(cellProps("FieldName", 0, field.Name))

    local valueProps = cellProps("FieldValue", 0.5, FieldFactory.formatValue(field.Value))
    valueProps.TextColor3 = valueTextColor(field.Value)
    valueProps.TextEditable = true
    local valueBox = Builder.TextBox(valueProps)

    local children: { Instance } = {
        nameLabel,
        Builder.Frame({
            Name = "Divider",
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.fromScale(0.5, 0),
            Size = UDim2.new(0, DIVIDER_WIDTH, 1, 0),
            BackgroundTransparency = 0,
            BackgroundColor3 = Builder.Theme.Colors.Border,
        }),
        valueBox,
    }

    local row = Builder.Frame({
        Name = field.Name,
        Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
        LayoutOrder = index,
        Attributes = { FieldName = field.Name },
        Children = children,
    })

    return { Instance = row, NameLabel = nameLabel, ValueBox = valueBox }
end

-- Shows `value` in an existing row's value cell (dimmed when nil). This also
-- replaces whatever text was typed into the cell.
function FieldFactory.setValue(row: FieldRow, value: any)
    Builder.apply(row.ValueBox, {
        Text = FieldFactory.formatValue(value),
        TextColor3 = valueTextColor(value),
    })
end

return FieldFactory
