local HttpService = game:GetService("HttpService")
local Selection = game:GetService("Selection")

local Builder = require(script.Parent.Builder)
local Button = require(script.Parent.Classes.Button)
local Popup = require(script.Parent.Classes.Popup)
local CursorChanger = require(script.Parent.Parent.Util.CursorChanger)
local PresetFactory = require(script.Parent.PresetFactory)
local FieldFactory = require(script.Parent.FieldFactory)
local Icons = require(script.Parent.Parent.Assets.Icons)
local TextToValue = require(script.Parent.Parent.Util.TextToValue)
local LightingHandlerTypes = require(script.Parent.Parent.Types.LightingHandlerTypes)
local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)
local PluginStorageTypes = require(script.Parent.Parent.Types.PluginStorageTypes)
local ZoneData = require(script.Parent.Parent.LightingHandler.ZoneData)
local PresetGui = {}
PresetGui.__index = PresetGui

local Storage: PluginStorageTypes.PluginStorage?
local LightingHandler: LightingHandlerTypes.LightingHandler?
local Toolbar: PluginToolbar
local Plugin: Plugin

local DISABLED_BUTTON_ICON: string = Icons.Toolbar.Disabled.Uri
local ENABLED_BUTTON_ICON: string = Icons.Toolbar.Enabled.Uri
local WIDGET_TITLE: string = "SFF Lighting Presets"

local LISTS_ROW_HEIGHT = 400 -- height of the preset list / property list row
local PRESET_LIST_WIDTH = 0.4 -- starting fraction of the row given to the preset list
local SPLITTER_WIDTH = 10 -- width of the drag handle between the two lists
local MIN_PANEL_WIDTH = 100 -- neither list can be dragged narrower than this
local BUTTON_TEXT_PADDING = UDim.new(0, 10) -- horizontal padding inside buttons
local SAVE_BUTTON_WIDTH = 72

-- Buttons in the action bar (row 2), in display order. Name is the key the
-- button is stored under in self.buttons. Enabled is the starting state.
local ACTION_BUTTONS = {
    { Name = "LoadSelected", Text = "Load Selected", Enabled = false },
    { Name = "ExportToPart", Text = "Export to Part", Enabled = false },
    { Name = "ImportFromPart", Text = "Import from Part", Enabled = true }, -- enabled for testing
    { Name = "ImportCurrentLighting", Text = "Import Current Lighting", Enabled = true },
    { Name = "Refresh", Text = "Refresh", Enabled = true}
}

-- Buttons that only work on a selected preset. Enabled while a preset is
-- selected, disabled when the selection is cleared.
local SELECTION_BUTTONS = { "LoadSelected", "ExportToPart" }

-- Callout box styles (last row), like markdown NOTE / WARNING alerts.
-- Color is a Builder.Theme.Colors key so it follows the Studio theme.
export type CalloutKind = "Note" | "Warning" | "Error"
local CALLOUT_STYLES: { [CalloutKind]: { Icon: string, Title: string, Color: string } } = {
    Note = { Icon = "stackable-i", Title = "NOTE", Color = "Note" },
    Warning = { Icon = "triangle-exclamation", Title = "WARNING", Color = "Warning" },
    Error = { Icon = "stackable-exclamation", Title = "ERROR", Color = "Error" },
}
local CALLOUT_ICON_SIZE = 16

-- Callout shown for the selected preset, by its source
local CALLOUT_TEXT = {
    Data = "Select a part and click Export to Part to write the current zone data. Pressing save will write to plugin storage only.",
    Part = "Zone parts cannot be deleted from here. Pressing save will overwrite the current attributes.",
}

------------------------------------------------------------------------------
-- Data helpers
------------------------------------------------------------------------------

--[[
    Turns a handle's zone data into field rows, ordered by
    LightingDataType.AttributeNames so the list reads the same for every
    preset. Fields the handle doesn't have are left out.
]]
local function handleToFields(handle: LightingDataType.Handle): { FieldFactory.FieldInfo }
    local data = handle:GetAll() :: { [string]: any }
    local fields: { FieldFactory.FieldInfo } = {}
    for _, name in LightingDataType.AttributeNames do
        local value = data[name]
        if value ~= nil then
            table.insert(fields, { Name = name, Value = value })
        end
    end
    return fields
end

local function trim(text: string): string
    return (string.match(text, "^%s*(.-)%s*$")) :: string
end

--[[
    The name shown in the preset list: the zone's Zone_Name when it has one,
    otherwise the handle tag.
]]
local function presetDisplayName(handleTag: string, handle: LightingDataType.Handle): string
    local zoneName = handle:Get("Zone_Name")
    return if type(zoneName) == "string" and zoneName ~= "" then zoneName else handleTag
end

------------------------------------------------------------------------------
-- Element builders
------------------------------------------------------------------------------

--[[
    A rounded, Studio-styled text button. Visuals only; wrap it with
    PresetGui:_trackButton to get signals, enabled state and cursor handling.
]]
local function studioButton(props: { [string]: any }): TextButton
    local children = {
        Builder.UICorner({}),
        Builder.UIStroke({ ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
        Builder.UIPadding({
            PaddingTop = UDim.new(),
            PaddingBottom = UDim.new(),
            PaddingLeft = BUTTON_TEXT_PADDING,
            PaddingRight = BUTTON_TEXT_PADDING,
        }),
    }
    props.Children = children
    props.BackgroundTransparency = 0
    props.BackgroundColor3 = Builder.Theme.Colors.Button
    return Builder.TextButton(props)
end

--[[
    A bordered panel holding a scrolling item list and a centred label shown
    while the list is empty. Items go into the returned list frame; the empty
    label sits outside the list so the list's layout doesn't move it.
]]
local function listPanel(name: string, emptyText: string, props: { [string]: any }): (Frame, ScrollingFrame, TextLabel)
    local list = Builder.ScrollingFrame({
        Name = "List",
        Size = UDim2.fromScale(1, 1),
        VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        Children = {
            Builder.UIPadding({}),
            Builder.UIListLayout({ FillDirection = Enum.FillDirection.Vertical }),
        },
    })

    local emptyLabel = Builder.TextLabel({
        Name = "EmptyLabel",
        Text = emptyText,
        TextColor3 = Builder.Theme.Colors.DimmedText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = true,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -12, 0, Builder.Theme.RowHeight),
        ZIndex = 2,
    })

    props.Name = name
    props.BackgroundTransparency = 0
    props.BackgroundColor3 = Builder.Theme.Colors.InputBackground
    props.Children = {
        Builder.UICorner({}),
        Builder.UIStroke({}),
        list,
        emptyLabel,
    }
    return Builder.Frame(props), list, emptyLabel
end

--[[
    A bordered callout box: an icon + title header over a wrapped body text.
    Grows to fit its text. Starts hidden; PresetGui:setCallout fills it in.
]]
local function calloutBox(): (Frame, TextLabel, TextLabel, TextLabel, UIStroke)
    local icon = Builder.IconLabel({
        Name = "Icon",
        Text = "",
        Size = UDim2.fromOffset(CALLOUT_ICON_SIZE, CALLOUT_ICON_SIZE),
        TextSize = CALLOUT_ICON_SIZE,
        LayoutOrder = 1,
    })
    local title = Builder.TextLabel({
        Name = "Title",
        Text = "",
        FontFace = Builder.Theme.FontBold,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, CALLOUT_ICON_SIZE),
        LayoutOrder = 2,
    })
    local body = Builder.TextLabel({
        Name = "Body",
        Text = "",
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        AutomaticSize = Enum.AutomaticSize.Y,
        Size = UDim2.fromScale(1, 0),
        LayoutOrder = 2,
    })
    local stroke = Builder.UIStroke({ ApplyStrokeMode = Enum.ApplyStrokeMode.Border })

    local box = Builder.Frame({
        Name = "Callout",
        AutomaticSize = Enum.AutomaticSize.Y,
        Visible = false,
        Children = {
            Builder.UICorner({}),
            stroke,
            Builder.UIPadding({}),
            Builder.UIListLayout({ FillDirection = Enum.FillDirection.Vertical }),
            Builder.Frame({
                Name = "Header",
                Size = UDim2.new(1, 0, 0, CALLOUT_ICON_SIZE),
                LayoutOrder = 1,
                Children = {
                    Builder.UIListLayout({
                        FillDirection = Enum.FillDirection.Horizontal,
                        VerticalAlignment = Enum.VerticalAlignment.Center,
                    }),
                    icon,
                    title,
                },
            }),
            body,
        },
    })
    return box, icon, title, body, stroke
end

function PresetGui.init(main)
    Storage = main.getStorage()
    LightingHandler = main.getLightingHandler()
    Toolbar = main.getToolbar()
    Plugin = main.getPlugin()
end

function PresetGui.new()
    local self = setmetatable({}, PresetGui)
    self:_initGui()
    return self
end

--[[
    Wraps a TextButton in a Button class and stores it in self.buttons under
    its Name.
]]
function PresetGui:_trackButton(instance: TextButton, options: Button.ButtonOptions?): Button.Button
    local button = Button.new(instance, options)
    self.buttons[instance.Name] = button
    return button
end

--[[
    Builds one preset row per handle currently loaded in LightingHandler.
    Each preset's Id is its handle tag, and self.presetHandles maps that Id
    back to the handle so selection can read its zone data. Rows are sorted
    by display name, since the handle dict has no order of its own.
]]
function PresetGui:loadPresets()
    table.clear(self.presetHandles)
    if not LightingHandler then
        self:setPresets({})
        return
    end

    local presets: { PresetFactory.PresetInfo } = {}
    for handleTag, handle in LightingHandler.getHandles() do
        self.presetHandles[handleTag] = handle
        table.insert(presets, {
            Id = handleTag,
            Name = presetDisplayName(handleTag, handle),
            Source = handle.Source,
        })
    end
    -- Zones first, then saved data, then imported presets; by name within each group
    local groups: { [string]: number } = {}
    for _, preset in presets do
        groups[preset.Id] = if preset.Source == "Part" then 1
            elseif LightingHandler.isImportedPreset(preset.Id) then 3
            else 2
    end
    table.sort(presets, function(a, b)
        if groups[a.Id] ~= groups[b.Id] then return groups[a.Id] < groups[b.Id] end
        if a.Name == b.Name then return a.Id < b.Id end
        return a.Name < b.Name
    end)

    self:setPresets(presets)
end

--[[
    Clears the preset list, the field list and the selection.
]]
function PresetGui:clearPresets()
    if self.selectedPresetId then
        self:selectPreset(nil) -- also clears the field list via newPresetSelected
    end
    table.clear(self.presetHandles)
    self:setPresets({})
    self:setFields({})
end

--[[
    Clears everything, rebuilds LightingHandler's handles from the current
    zone parts and saved presets, then loads them into the list again.
]]
function PresetGui:refresh()
    self:clearPresets()
    if LightingHandler then
        LightingHandler.refresh()
    end
    self:loadPresets()
end

--[[
    Replaces the preset list's contents with one row per preset and shows
    the empty label when there are none.
]]
function PresetGui:setPresets(presets: { PresetFactory.PresetInfo })
    for _, row in self.presetRows do
        row.Instance:Destroy()
    end
    table.clear(self.presetRows)
    table.clear(self.presetInfos)

    -- Keep the selection if the selected preset is still in the new list.
    local previousSelection = self.selectedPresetId
    self.selectedPresetId = nil

    for i, preset in presets do
        local row = PresetFactory.new(preset, i)
        local id = preset.Id
        -- Connections end when the row is destroyed.
        row.Instance.Activated:Connect(function()
            self:selectPreset(id)
        end)
        row.DeleteButton.Activated:Connect(function()
            self:removePreset(id)
        end)
        row.Instance.Parent = self.presetList
        self.presetRows[id] = row
        self.presetInfos[id] = preset
    end

    if previousSelection and self.presetRows[previousSelection] then
        self.selectedPresetId = previousSelection
        PresetFactory.setSelected(self.presetRows[previousSelection], true)
    end

    self.presetEmptyLabel.Visible = #presets == 0
end

--[[
    Selects the preset with `presetId`, deselecting any previous selection,
    then calls newPresetSelected. Selecting the already-selected preset does
    nothing. Pass nil to clear the selection.
]]
function PresetGui:selectPreset(presetId: string?)
    if presetId == self.selectedPresetId then return end
    if presetId and not self.presetRows[presetId] then return end

    local previous = self.selectedPresetId and self.presetRows[self.selectedPresetId]
    if previous then
        PresetFactory.setSelected(previous, false)
    end

    self.selectedPresetId = presetId
    if presetId then
        PresetFactory.setSelected(self.presetRows[presetId], true)
    end

    self:newPresetSelected(presetId, if presetId then self.presetInfos[presetId] else nil)
end

--[[
    Hook: called whenever the selected preset changes (nil when cleared).
    Other systems (property list, action buttons, ...) trigger from here.
]]
function PresetGui:newPresetSelected(presetId: string?, preset: PresetFactory.PresetInfo?)
    local handle = presetId and self.presetHandles[presetId]
    self:_beginEditState(if handle then handle:GetAll() else nil)
    if handle then
        -- Part presets also select their zone part in Studio so it's easy to find
        if handle.Source == LightingDataType.HandleSourceEnum.Part then
            local part = handle:GetSourcePart()
            if part and part.Parent then
                Selection:Set({ part })
            end
        end
        self:setFields(handleToFields(handle))
        local zoneName = handle:Get("Zone_Name")
        self.nameBox.Text = if type(zoneName) == "string" then zoneName
            elseif preset then preset.Name
            else ""
    else
        self:setFields({})
    end
    self:updateSelectionButtons()
    self:updateCanSave()
    self:_updateSelectionCallout(preset)
end

------------------------------------------------------------------------------
-- Callout (last row)
------------------------------------------------------------------------------

--[[
    Shows the callout box as a `kind` ("Note", "Warning" or "Error") with
    `text` as its description. Pass nil for `kind` to hide it.
]]
function PresetGui:setCallout(kind: CalloutKind?, text: string?)
    if not kind then
        self:setCalloutEnabled(false)
        return
    end
    local style = CALLOUT_STYLES[kind]
    local color = (Builder.Theme.Colors :: any)[style.Color]
    Builder.apply(self.calloutIcon, { Text = style.Icon, TextColor3 = color })
    Builder.apply(self.calloutTitle, { Text = style.Title, TextColor3 = color })
    Builder.apply(self.calloutStroke, { Color = color })
    self.calloutBody.Text = text or ""
    self:setCalloutEnabled(true)
end

-- Shows or hides the callout box without changing its contents.
function PresetGui:setCalloutEnabled(enabled: boolean)
    self.callout.Visible = enabled
end

-- Picks the callout for the selected preset: hidden with no selection,
-- otherwise a note that depends on where the preset comes from.
function PresetGui:_updateSelectionCallout(preset: PresetFactory.PresetInfo?)
    if not preset then
        self:setCallout(nil)
    else
        self:setCallout("Note", if preset.Source == "Part" then CALLOUT_TEXT.Part else CALLOUT_TEXT.Data)
    end
end

--[[
    Reports an aborted action: prints `message` to the output and shows it
    as an error callout. It stays until the selection changes or another
    message replaces it.
]]
function PresetGui:showError(message: string)
    warn(`[PresetGui] {message}`)
    self:setCallout("Error", message)
end

--[[
    Reports warnings from an action that still went through (e.g. the list
    Editor.update returns): prints each one and shows them all, one per
    line, as a warning callout. Does nothing for an empty list.
]]
function PresetGui:showWarnings(warnings: { string })
    if #warnings == 0 then return end
    for _, message in warnings do
        warn(`[PresetGui] {message}`)
    end
    self:setCallout("Warning", table.concat(warnings, "\n"))
end

------------------------------------------------------------------------------
-- Edit state
--
-- Each selection starts an edit state: originalData is a snapshot of the
-- selected preset's zone data, currentData is a copy that edits write to.
-- Both are nil while nothing is selected. Save is only allowed while the two
-- differ (see validateSave), so editing a field back to its original value
-- turns Save off again.
------------------------------------------------------------------------------

--[[
    Starts a new edit state from `data` (nil clears it). Called on every
    selection change, so edits never carry over to another preset.
]]
function PresetGui:_beginEditState(data: LightingDataType.ZoneData?)
    self.originalData = if data then table.clone(data) else nil
    self.currentData = if data then table.clone(data) else nil
end

-- Whether the selected preset's current data differs from its original data.
function PresetGui:isZoneDataModified(): boolean
    if not self.originalData or not self.currentData then return false end
    return ZoneData.isModified(self.originalData, self.currentData)
end

-- Names of the fields edited since the preset was selected, sorted.
function PresetGui:getChangedFields(): { string }
    if not self.originalData or not self.currentData then return {} end
    return ZoneData.getChangedFields(self.originalData, self.currentData)
end

-- The field's value in the current (edited) data, or nil.
function PresetGui:getFieldValue(name: string): any
    local current = self.currentData :: { [string]: any }?
    return if current then current[name] else nil
end

--[[
    Entry point for every field edit. Writes `value` (nil removes the field)
    into the current data, updates the field's row and re-checks whether
    Save is allowed. Does nothing while no preset is selected.
]]
function PresetGui:setFieldValue(name: string, value: any)
    local current = self.currentData :: { [string]: any }?
    if not current then return end

    current[name] = value
    local row = self.fieldRowsByName[name]
    if row then
        FieldFactory.setValue(row, value)
    end
    self:updateCanSave()
end

--[[
    The type a field's text is parsed as: the typeof() of its original
    value, falling back to its current value. nil when neither exists.
]]
function PresetGui:getFieldType(name: string): string?
    local original = self.originalData :: { [string]: any }?
    local value = if original and original[name] ~= nil then original[name] else self:getFieldValue(name)
    return if value ~= nil then typeof(value) else nil
end

--[[
    Called when a field's value box loses focus. Parses `text` as the
    field's type and passes the result to setFieldValue. Text that can't be
    parsed is put back to the current value and reported as an error.
]]
function PresetGui:_onFieldInputFinished(name: string, text: string)
    local row = self.fieldRowsByName[name]
    if not row or not self.currentData then return end

    local current = self:getFieldValue(name)
    -- Text left as shown is not an edit. Display text is rounded (numbers to
    -- 3 decimals, colors to 0-255), so parsing it back could change the value.
    if trim(text) == FieldFactory.formatValue(current) then
        FieldFactory.setValue(row, current)
        return
    end

    local valueType = self:getFieldType(name)
    if not valueType then
        FieldFactory.setValue(row, current)
        return
    end

    local ok, result = TextToValue.parse(text, valueType)
    if not ok then
        FieldFactory.setValue(row, current)
        self:showError(`{name}: {result}`)
        return
    end

    if result == current then
        -- Unchanged; still normalise the text (e.g. " 1.50 " -> "1.5").
        FieldFactory.setValue(row, current)
        return
    end
    self:setFieldValue(name, result)
end

------------------------------------------------------------------------------
-- Button state
------------------------------------------------------------------------------

--[[
    Enables or disables each tracked button named in `names`. Unknown names
    are ignored.
]]
function PresetGui:setButtonsEnabled(names: { string }, enabled: boolean)
    for _, name in names do
        local button = self.buttons[name]
        if button then
            button:setEnabled(enabled)
        end
    end
end

--[[
    Enables the selection-dependent action buttons (SELECTION_BUTTONS) while
    a preset is selected and disables them otherwise.
]]
function PresetGui:updateSelectionButtons()
    self:setButtonsEnabled(SELECTION_BUTTONS, self.selectedPresetId ~= nil)
end

--[[
    Whether the current state allows a save: only while the selected
    preset's data has been modified.
]]
function PresetGui:validateSave(): boolean
    return self:isZoneDataModified()
end

--[[
    Re-runs validateSave, stores the result in self.canSave and updates the
    Save button to match.
]]
function PresetGui:updateCanSave()
    self.canSave = self:validateSave()
    self:_refreshSaveButton()
end

-- Syncs the Save button's enabled state with self.canSave.
function PresetGui:_refreshSaveButton()
    local saveButton = self.buttons.Save
    if saveButton then
        saveButton:setEnabled(self.canSave)
    end
end

--[[
    Saves the selected preset's edited data back to where it came from:
      Part source: asks for confirmation, then writes the data to the zone
                   part's attributes.
      Data source: overwrites the preset's file in plugin storage.
    The result is shown in the callout. Save stays disabled while the
    confirm popup is open, so it can't be opened twice.
]]
function PresetGui:save()
    if not self.canSave or not LightingHandler then return end
    local presetId = self.selectedPresetId
    local handle = presetId and self.presetHandles[presetId]
    if not presetId or not handle or not self.currentData then return end
    local data = table.clone(self.currentData)

    self.canSave = false
    self:_refreshSaveButton()

    if handle.Source == LightingDataType.HandleSourceEnum.Part then
        local part = handle:GetSourcePart()
        if not part or not part.Parent then
            self:showError(`The zone part for "{presetId}" no longer exists. Refresh the list`)
            self:updateCanSave()
            return
        end

        self:_confirmExportToPart(part, data, function(exported: boolean)
            if exported then
                self:_onSaved(presetId, part)
                self:setCallout("Note", `Saved zone data to the attributes of "{part:GetFullName()}"`)
            elseif self.selectedPresetId == presetId then
                -- Cancelled or failed: edits are kept, so allow saving again
                self:updateCanSave()
            end
        end)
        return
    end

    local path = LightingHandler.getPresetPath(presetId)
    if not path then
        self:showError(`"{presetId}" has no preset file to save to`)
        self:updateCanSave()
        return
    end

    local ok, message = LightingHandler.exportToFile(data, path)
    if not ok then
        self:showError(`Could not save "{path}": {message or "unknown error"}`)
        self:updateCanSave()
        return
    end
    self:_onSaved(presetId, data)
    self:setCallout("Note", `Saved zone data to preset "{path}"`)
end

--[[
    After a successful save, rebuilds the preset's handle from what was
    written (`input` is the zone part or the saved data), reloads the list
    and, if the preset is still selected, starts a fresh edit state from it
    so Save turns off until the next edit.
]]
function PresetGui:_onSaved(presetId: string, input: BasePart | LightingDataType.ZoneData)
    if not LightingHandler then return end

    local ok, result = pcall(LightingHandler.buildHandle, presetId, input :: any)
    if not ok then
        self:showError(`Saved, but could not reload "{presetId}": {result}`)
        return
    end
    local handle = result :: LightingDataType.Handle

    -- Keeps the selection; the display name may have changed with Zone_Name
    self:loadPresets()
    if self.selectedPresetId == presetId then
        self:_beginEditState(handle:GetAll())
        self:setFields(handleToFields(handle))
        self:updateCanSave()
    end
end

------------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------------

--[[
    Applies the selected preset's zone data to Lighting through the
    LightingHandler's Editor.
]]
function PresetGui:loadSelected()
    local handle = self.selectedPresetId and self.presetHandles[self.selectedPresetId]
    if not handle or not LightingHandler then return end

    local ok, result = pcall(LightingHandler.Editor.update, handle:GetAll())
    if not ok then
        self:showError(`Could not load "{self.selectedPresetId}": {result}`)
        return
    end
    self:showWarnings(result)
end

-- First BasePart in the Studio selection, if any
local function getSelectedPart(): BasePart?
    for _, instance in Selection:Get() do
        if instance:IsA("BasePart") then
            return instance
        end
    end
    return nil
end

--[[
    Reads the selected part's zone data, writes it to a new preset file named
    imported_{partName}_{UniqueId}, refreshes the list and selects the new preset.
]]
function PresetGui:importFromPart()
    if not LightingHandler then return end

    local part = getSelectedPart()
    if not part then
        self:showError("Select a part to import from")
        return
    end

    local ok, result = LightingHandler.importFromPart(part)
    if not ok then
        self:showError(result :: string)
        return
    end
    local data = result :: LightingDataType.ZoneData

    -- Both mean the wrong part was picked, so don't import
    local zoneName = (data :: any).Zone_Name
    if type(zoneName) ~= "string" or zoneName == "" then
        self:showError(`"{part:GetFullName()}" has no Zone_Name; is this a zone part? Import cancelled`)
        return
    end
    if part:GetAttribute("ReferencePart") ~= nil then
        self:showError(`"{part:GetFullName()}" has a ReferencePart, so it holds no zone data of its own. Import cancelled`)
        return
    end

    -- Slashes would be read as subfolders by the storage paths
    local safeName = string.gsub(part.Name, "[/\\]", "_")
    local uniqueId = string.gsub(HttpService:GenerateGUID(false), "-", "")
    local presetName = `{LightingHandler.IMPORTED_PREFIX}{safeName}_{uniqueId}`

    local written, message = LightingHandler.exportToFile(data, presetName)
    if not written then
        self:showError(`Could not save imported preset: {message}`)
        return
    end

    self:refresh()
    self:selectPreset(LightingHandler.getPresetTag(presetName))
end

--[[
    Reads the place's current lighting through the Editor, gives it a generic
    Zone_Name (Import_{UniqueId}), writes it to a new preset file named
    imported_lighting_{UniqueId}, refreshes the list and selects the new preset.
    Fields the Editor doesn't read are left out, so they keep their defaults.
]]
function PresetGui:importCurrentLighting()
    if not LightingHandler then return end

    local ok, result = LightingHandler.importFromLighting()
    if not ok then
        self:showError(result :: string)
        return
    end
    local data = result :: LightingDataType.ZoneData

    local uniqueId = string.gsub(HttpService:GenerateGUID(false), "-", "")
    ;(data :: any).Zone_Name = `Import_{uniqueId}`
    local presetName = `{LightingHandler.IMPORTED_PREFIX}lighting_{uniqueId}`

    local written, message = LightingHandler.exportToFile(data, presetName)
    if not written then
        self:showError(`Could not save imported lighting: {message}`)
        return
    end

    self:refresh()
    self:selectPreset(LightingHandler.getPresetTag(presetName))
end

--[[
    Asks for confirmation, then writes `data` to `part`'s attributes through
    LightingHandler.exportToPart. Failures are shown as an error callout.
    `onDone` (optional) is called with whether the export happened: false
    when cancelled or failed.
]]
function PresetGui:_confirmExportToPart(part: BasePart, data: LightingDataType.ZoneData, onDone: ((exported: boolean) -> ())?)
    local confirmPopup = Popup.new(
        `Are you sure you want to export attributes to "{part.Name}"?\nThis will overwrite existing attributes.`,
        "Confirm",
        "Cancel",
        { Default = "Confirm" }
    )
    confirmPopup.ActionChosen:Once(function(action: string)
        local exported = false
        if action == "Confirm" and LightingHandler then
            local ok, message = LightingHandler.exportToPart(data, part)
            if ok then
                exported = true
            else
                self:showError(message or `Could not export to "{part:GetFullName()}"`)
            end
        end
        if onDone then
            onDone(exported)
        end
    end)
end

--[[
    Asks for confirmation, then writes the selected preset's current (edited)
    zone data to the part selected in Studio. The preset itself is not saved.
]]
function PresetGui:exportToPart()
    local data = self.currentData
    if not data then return end

    local part = getSelectedPart()
    if not part then
        self:showError("Select a part to export to")
        return
    end

    self:_confirmExportToPart(part, table.clone(data), function(exported: boolean)
        if exported then
            self:setCallout("Note", `Exported zone data to the attributes of "{part:GetFullName()}"`)
        end
    end)
end

--[[
    Called when a preset row's delete button is pressed. Deletes the preset's
    source file, clears the selection and refreshes the list.
]]
function PresetGui:removePreset(presetId: string)
    if not LightingHandler then return end

    local ok, message = LightingHandler.deletePreset(presetId)
    if not ok then
        self:showError(`Could not delete "{presetId}": {message}`)
        return
    end

    self:selectPreset(nil)
    self:refresh()
end

--[[
    Replaces the property list's contents with one editable row per field
    and shows the empty label when there are none. Finishing an edit in a
    row's value box goes to _onFieldInputFinished.
]]
function PresetGui:setFields(fields: { FieldFactory.FieldInfo })
    for _, row in self.fieldRows do
        row.Instance:Destroy()
    end
    table.clear(self.fieldRows)
    table.clear(self.fieldRowsByName)

    for i, field in fields do
        local row = FieldFactory.new(field, i)
        local fieldName = field.Name
        -- Ends when the row is destroyed above.
        row.ValueBox.FocusLost:Connect(function()
            self:_onFieldInputFinished(fieldName, row.ValueBox.Text)
        end)
        row.Instance.Parent = self.propertyList
        table.insert(self.fieldRows, row)
        self.fieldRowsByName[field.Name] = row
    end

    self.propertyEmptyLabel.Visible = #fields == 0
end

function PresetGui:_enabled()
    if not self.button then return end
    self.button.Icon = ENABLED_BUTTON_ICON
end

function PresetGui:_disabled()
    if not self.button then return end
    self.button.Icon = DISABLED_BUTTON_ICON
end

--[[
    Appends an element as the next row of the body.
    The row always spans the full width. Its height is kept if the element has
    one (Size.Y or AutomaticSize); otherwise it gets Theme.RowHeight.
]]
function PresetGui:addRow<T>(element: T & GuiObject): T
    self._rowCount += 1

    local height = element.Size.Y
    local autoY = element.AutomaticSize == Enum.AutomaticSize.Y
        or element.AutomaticSize == Enum.AutomaticSize.XY
    if height.Scale == 0 and height.Offset == 0 and not autoY then
        height = UDim.new(0, Builder.Theme.RowHeight)
    end

    element.Size = UDim2.new(UDim.new(1, 0), height)
    element.LayoutOrder = self._rowCount
    element.Parent = self.body
    return element
end

--[[
    Makes `splitter` a horizontal drag handle that divides `row` between the
    left and right panels. The split is stored as a fraction of the row width,
    so it keeps its proportions when the widget is resized.

    While dragging, a transparent overlay covers the whole widget and tracks
    the mouse, so the drag keeps working when the cursor moves off the thin
    handle or over the lists.
]]
function PresetGui:_initSplitter(row: Frame, splitter: TextButton, left: Frame, right: Frame)
    local halfHandle = SPLITTER_WIDTH / 2

    local function setSplit(ratio: number)
        self._splitRatio = ratio
        left.Size = UDim2.new(ratio, -halfHandle, 1, 0)
        right.Size = UDim2.new(1 - ratio, -halfHandle, 1, 0)
    end
    setSplit(PRESET_LIST_WIDTH)

    local function dragTo(mouseX: number)
        local width = row.AbsoluteSize.X
        if width <= 0 then return end
        local minX = MIN_PANEL_WIDTH + halfHandle
        local x = math.clamp(mouseX - row.AbsolutePosition.X, minX, math.max(minX, width - minX))
        setSplit(x / width)
    end

    local function setHighlighted(on: boolean)
        Builder.apply(splitter, {
            TextColor3 = if on then Builder.Theme.Colors.Text else Builder.Theme.Colors.DimmedText,
        })
    end

    local dragging = false
    local overlay: TextButton

    -- True if the mouse is over the handle. Checked by position because the
    -- overlay hides the handle during a drag, so its MouseEnter/Leave can't be
    -- trusted when the drag ends.
    local function mouseOverSplitter(): boolean
        local mouse = self.widget:GetRelativeMousePosition()
        local pos, size = splitter.AbsolutePosition, splitter.AbsoluteSize
        return mouse.X >= pos.X and mouse.X <= pos.X + size.X
            and mouse.Y >= pos.Y and mouse.Y <= pos.Y + size.Y
    end

    local function stopDrag()
        if not dragging then return end
        dragging = false
        overlay.Visible = false
        if mouseOverSplitter() then
            CursorChanger.openHand()
        else
            setHighlighted(false)
            CursorChanger.setDefaultIcon()
        end
    end

    overlay = Builder.TextButton({
        Name = "SplitterDragOverlay",
        Text = "",
        Size = UDim2.fromScale(1, 1),
        ZIndex = 100,
        Visible = false,
        Parent = self.widget,
        Events = {
            InputChanged = function(input: InputObject)
                if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
                    dragTo(self.widget:GetRelativeMousePosition().X)
                end
            end,
            InputEnded = function(input: InputObject)
                if input.UserInputType == Enum.UserInputType.MouseButton1 then
                    stopDrag()
                end
            end,
        },
    })

    Builder.apply(splitter, {
        Events = {
            MouseButton1Down = function()
                dragging = true
                overlay.Visible = true
                setHighlighted(true)
                CursorChanger.closedHand()
            end,
            MouseEnter = function()
                if dragging then return end
                setHighlighted(true)
                CursorChanger.openHand()
            end,
            MouseLeave = function()
                if dragging then return end
                setHighlighted(false)
                CursorChanger.setDefaultIcon()
            end,
        },
    })
end

function PresetGui:_initGui()
    local toggleButton = Toolbar:CreateButton(
        "Lighting Presets",
        "Open or close the lighting preset panel",
        tostring(DISABLED_BUTTON_ICON)
    )
    self.button = toggleButton

    local widgetInfo = DockWidgetPluginGuiInfo.new(
        Enum.InitialDockState.Left, -- Initial dock state
        false, -- Initially enabled
        false, -- Override previous enabled state
        800, -- Default width
        800, -- Default height
        150, -- Minimum width
        100  -- Minimum height
    )

    local widget = Plugin:CreateDockWidgetPluginGuiAsync("SFFLightingPreset", widgetInfo)
    widget.Title = WIDGET_TITLE

    self.widget = widget

    -- Body: a vertical row list. Every element added with addRow() falls
    -- under the previous one, full width, in insertion order (like tkinter's
    -- pack(side="top", fill="x")). Scrolls when rows overflow the widget.
    self._rowCount = 0
    self.body = Builder.ScrollingFrame({
        Name = "Body",
        Size = UDim2.fromScale(1, 1),
        VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        Parent = widget,
        Children = {
            Builder.UIPadding({}),
            Builder.UIListLayout({
                FillDirection = Enum.FillDirection.Vertical,
                HorizontalAlignment = Enum.HorizontalAlignment.Left,
                VerticalAlignment = Enum.VerticalAlignment.Top,
                Padding = Builder.Theme.RowSpacing,
            }),
        },
    })

    -- Every Button class created by this GUI, keyed by name, for wiring up later.
    self.buttons = {} :: { [string]: Button.Button }

    -- Row 1: preset list (left), drag handle, property name/value list (right)
    local presetPanel, presetList, presetEmptyLabel = listPanel("PresetPanel", "No presets", {
        LayoutOrder = 1,
    })
    local propertyPanel, propertyList, propertyEmptyLabel = listPanel("PropertyPanel", "No preset selected", {
        LayoutOrder = 3,
    })
    self.presetList = presetList
    self.presetEmptyLabel = presetEmptyLabel
    self.presetRows = {} :: { [string]: PresetFactory.PresetRow }
    self.presetInfos = {} :: { [string]: PresetFactory.PresetInfo }
    self.selectedPresetId = nil :: string?
    self.presetHandles = {} :: { [string]: LightingDataType.Handle } -- preset Id (handle tag) -> handle
    self.propertyList = propertyList
    self.propertyEmptyLabel = propertyEmptyLabel
    self.fieldRows = {} :: { FieldFactory.FieldRow }
    self.fieldRowsByName = {} :: { [string]: FieldFactory.FieldRow }
    -- Edit state for the selected preset (see "Edit state" above)
    self.originalData = nil :: LightingDataType.ZoneData?
    self.currentData = nil :: LightingDataType.ZoneData?

    local splitter = Builder.TextButton({
        Name = "Splitter",
        Text = ":",
        FontFace = Builder.Theme.FontBold,
        TextColor3 = Builder.Theme.Colors.DimmedText,
        Size = UDim2.new(0, SPLITTER_WIDTH, 1, 0),
        LayoutOrder = 2,
    })

    local listsRow = self:addRow(Builder.Frame({
        Name = "Lists",
        Size = UDim2.new(1, 0, 0, LISTS_ROW_HEIGHT),
        Children = {
            Builder.UIListLayout({ FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new() }),
            presetPanel,
            splitter,
            propertyPanel,
        },
    }))

    self:_initSplitter(listsRow, splitter, presetPanel, propertyPanel)

    -- Row 2: action buttons
    local actionBar = self:addRow(Builder.Frame({
        Name = "Actions",
        Children = {
            Builder.UIListLayout({ FillDirection = Enum.FillDirection.Horizontal }),
        },
    }))
    for i, info in ACTION_BUTTONS do
        self:_trackButton(studioButton({
            Name = info.Name,
            Text = info.Text,
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.fromScale(0, 1),
            LayoutOrder = i,
            Parent = actionBar,
        }), { Enabled = info.Enabled })
    end

    -- Row 3: preset name entry (left) and save button (right)
    self.nameBox = Builder.TextBox({
        Name = "NameBox",
        PlaceholderText = "Preset name",
        Text = "",
        Size = UDim2.new(1, -(SAVE_BUTTON_WIDTH + Builder.Theme.Spacing.Offset), 1, 0),
        BackgroundTransparency = 0,
        BackgroundColor3 = Builder.Theme.Colors.InputBackground,
        LayoutOrder = 1,
        Children = {
            Builder.UICorner({}),
            Builder.UIStroke({ ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
            Builder.UIPadding({ PaddingTop = UDim.new(), PaddingBottom = UDim.new() }),
        },
    })
    local saveButton = self:_trackButton(studioButton({
        Name = "Save",
        Text = "Save",
        Size = UDim2.new(0, SAVE_BUTTON_WIDTH, 1, 0),
        LayoutOrder = 2,
    }), { Enabled = false })
    self.canSave = false
    self.saveBar = self:addRow(Builder.Frame({
        Name = "SaveBar",
        Children = {
            Builder.UIListLayout({ FillDirection = Enum.FillDirection.Horizontal }),
            self.nameBox,
            saveButton.Instance,
        },
    }))

    -- Row 4 (last): callout box, hidden until setCallout is called
    local callout, calloutIcon, calloutTitle, calloutBody, calloutStroke = calloutBox()
    self.callout = self:addRow(callout)
    self.calloutIcon = calloutIcon
    self.calloutTitle = calloutTitle
    self.calloutBody = calloutBody
    self.calloutStroke = calloutStroke

    self:setFields({})
    self:loadPresets()

    if widget.Enabled then
        self:_enabled()
    else
        self:_disabled()
    end

    -- Connections
    self.buttons.Refresh.Click:Connect(function()
        self:refresh()
    end)
    self.buttons.Save.Click:Connect(function()
        self:save()
    end)
    self.buttons.LoadSelected.Click:Connect(function()
        self:loadSelected()
    end)
    self.buttons.ImportFromPart.Click:Connect(function()
        self:importFromPart()
    end)
    self.buttons.ImportCurrentLighting.Click:Connect(function()
        self:importCurrentLighting()
    end)
    self.buttons.ExportToPart.Click:Connect(function()
        self:exportToPart()
    end)

    toggleButton.Click:Connect(function()
        if not widget.Enabled then
            self:_enabled()
        else
            self:_disabled()
        end
        widget.Enabled = not widget.Enabled
    end)
end


return PresetGui