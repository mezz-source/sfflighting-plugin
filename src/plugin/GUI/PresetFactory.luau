--!strict
--[[
    PresetFactory
    Builds preset list rows from data:

        [icon] Preset Name                              [trash]

    The whole row is a Studio-styled TextButton (selects the preset). The
    left icon shows where the preset's data comes from (Data -> DataOnly,
    Part -> Zone). The trash glyph sits in a smaller button of its own on
    the right, for removing the preset. Visuals only (plus setSelected for the
    selected look); wiring is up to the caller.
]]

local Builder = require(script.Parent.Builder)
local Icons = require(script.Parent.Parent.Assets.Icons)
local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)

local PresetFactory = {}

export type PresetInfo = {
    Id: string,
    Name: string,
    Source: LightingDataType.HandleSource,
}

export type PresetRow = {
    Instance: TextButton,
    NameLabel: TextLabel,
    DeleteButton: TextButton,
}

-- Row styles by selection state, applied through Builder.apply so the
-- themed colors stay bound. Selected uses each color's Selected modifier.
local NORMAL_STYLE = {
    Background = Builder.Theme.Colors.ButtonAlt,
    Text = Builder.Theme.Colors.Text,
}
local SELECTED_STYLE = {
    Background = Builder.Theme.Colors.ButtonAltSelected,
    Text = Builder.Theme.Colors.SelectedText,
}

local ROW_HEIGHT = 28
local SOURCE_ICON_SIZE = 16
local DELETE_BUTTON_SIZE = 20
local DELETE_ICON_SIZE = 13
local INNER_PADDING = 6 -- left/right padding inside the row
local GAP = 6 -- space between icon, name and delete button

local SOURCE_ICONS: { [LightingDataType.HandleSource]: Content } = {
    Data = Icons.PresetIcons.DataOnly,
    Part = Icons.PresetIcons.Zone,
}

local function studioStyle(cornerRadius: UDim?, omitStroke: boolean?): { Instance? }
    return {
        Builder.UICorner(if cornerRadius then { CornerRadius = cornerRadius } else {}),
        not omitStroke and Builder.UIStroke({ ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) or nil,
    }
end

local function deleteButton(): TextButton
    local children = studioStyle(nil, true)
    table.insert(children, Builder.IconLabel({
        Name = "Glyph",
        Text = "trash-can",
        TextSize = DELETE_ICON_SIZE,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
    }))

    return Builder.TextButton({
        Name = "Delete",
        Text = "",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -INNER_PADDING, 0.5, 0),
        Size = UDim2.fromOffset(DELETE_BUTTON_SIZE, DELETE_BUTTON_SIZE),
        BackgroundTransparency = 1,
        BackgroundColor3 = Color3.new(1,0,0),
        Children = children,
    })
end

-- Builds one row for `preset`. `index` sets its LayoutOrder in the list.
function PresetFactory.new(preset: PresetInfo, index: number): PresetRow
    local nameOffset = INNER_PADDING + SOURCE_ICON_SIZE + GAP
    local nameRightInset = INNER_PADDING + DELETE_BUTTON_SIZE + GAP

    local delete = deleteButton()
    local children = studioStyle()
    
    table.insert(children, Builder.ImageLabel({
        Name = "SourceIcon",
        ImageContent = SOURCE_ICONS[preset.Source],
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, INNER_PADDING, 0.5, 0),
        Size = UDim2.fromOffset(SOURCE_ICON_SIZE, SOURCE_ICON_SIZE),
    }))
    local nameLabel = Builder.TextLabel({
        Name = "PresetName",
        Text = preset.Name,
        Position = UDim2.fromOffset(nameOffset, 0),
        Size = UDim2.new(1, -(nameOffset + nameRightInset), 1, 0),
    })
    table.insert(children, nameLabel)
    table.insert(children, delete)

    local row = Builder.TextButton({
        Name = preset.Name,
        Text = "",
        Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
        LayoutOrder = index,
        BackgroundTransparency = 0,
        BackgroundColor3 = NORMAL_STYLE.Background,
        Attributes = { PresetId = preset.Id, Source = preset.Source },
        Children = children,
    })

    delete.MouseEnter:Connect(function(_: number, _: number)
        delete.BackgroundTransparency = 0.7
    end)

    delete.MouseLeave:Connect(function(_: number, _: number)
        delete.BackgroundTransparency = 1
    end)

    -- You can't delete sources with parts (its pretty catestrophic by accident)
    if preset.Source == "Part" then
        delete.Active = false
        delete.Visible = false
    end

    return { Instance = row, NameLabel = nameLabel, DeleteButton = delete }
end

-- Switches `row` between its normal and selected look.
function PresetFactory.setSelected(row: PresetRow, selected: boolean)
    local style = if selected then SELECTED_STYLE else NORMAL_STYLE
    Builder.apply(row.Instance, { BackgroundColor3 = style.Background })
    Builder.apply(row.NameLabel, { TextColor3 = style.Text })
end

return PresetFactory
