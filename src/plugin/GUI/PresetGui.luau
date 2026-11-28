local Builder = require(script.Parent.Builder)
local Button = require(script.Parent.Classes.Button)
local CursorChanger = require(script.Parent.Parent.Util.CursorChanger)
local Icons = require(script.Parent.Parent.Assets.Icons)
local LightingHandlerTypes = require(script.Parent.Parent.Types.LightingHandlerTypes)
local PluginStorageTypes = require(script.Parent.Parent.Types.PluginStorageTypes)
local PresetGui = {}
PresetGui.__index = PresetGui

local Storage: PluginStorageTypes.PluginStorage?
local LightingHandler: LightingHandlerTypes.LightingHandler?
local Toolbar: PluginToolbar
local Plugin: Plugin

local DISABLED_BUTTON_ICON: string = Icons.Toolbar.Disabled.Uri
local ENABLED_BUTTON_ICON: string = Icons.Toolbar.Enabled.Uri
local WIDGET_TITLE: string = "SFF Lighting Presets"

local LISTS_ROW_HEIGHT = 240 -- height of the preset list / property list row
local PRESET_LIST_WIDTH = 0.4 -- starting fraction of the row given to the preset list
local SPLITTER_WIDTH = 10 -- width of the drag handle between the two lists
local MIN_PANEL_WIDTH = 100 -- neither list can be dragged narrower than this
local BUTTON_TEXT_PADDING = UDim.new(0, 10) -- horizontal padding inside buttons
local SAVE_BUTTON_WIDTH = 72

-- Buttons in the action bar (row 2), in display order. Name is the key the
-- button is stored under in self.buttons. Enabled is the starting state.
local ACTION_BUTTONS = {
    { Name = "LoadSelected", Text = "Load Selected", Enabled = false }, -- enabled for testing
    { Name = "DeleteSelected", Text = "Delete Selected", Enabled = false }, -- enabled for testing
}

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
        800, -- Minimum width
        800  -- Minimum height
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
    self.propertyList = propertyList
    self.propertyEmptyLabel = propertyEmptyLabel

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
    self:addRow(Builder.Frame({
        Name = "SaveBar",
        Children = {
            Builder.UIListLayout({ FillDirection = Enum.FillDirection.Horizontal }),
            self.nameBox,
            saveButton.Instance,
        },
    }))

    if widget.Enabled then
        self:_enabled()
    else
        self:_disabled()
    end

    -- Connections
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