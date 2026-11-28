--!strict
--[[
    Popup
    A small floating confirm dialog, about the size of Studio's own
    "Save changes?" window, with a message and a row of action buttons.
    Call Popup.init(Main) once from Main.init before creating popups.

    Usage:
        local confirmPopup = Popup.new("Export zone data to PartName?", "Confirm", "Cancel", { Default = "Confirm" })
        confirmPopup.ActionChosen:Once(function(action: string)
            if action == "Confirm" then
                ...
            end
        end)

    Arguments after the message are button names, in display order (left to
    right). An options table may be passed last:
        Default : string?  button drawn in the main button color; the rest
                           use ButtonAlt
        Title   : string?  widget title, defaults to DEFAULT_TITLE

    ActionChosen fires once, with the chosen button's name. Closing the
    widget (its X button, or anything else disabling it) fires "Cancel",
    whether or not there is a Cancel button. The popup destroys itself after
    firing, so new() is called again for each prompt.

    Popup.new yields while Studio creates the widget.
]]

local HttpService = game:GetService("HttpService")

local Builder = require(script.Parent.Parent.Builder)
local Button = require(script.Parent.Button)
local Signal = require(script.Parent.Parent.Parent.Util.Signal)

local Colors = Builder.Theme.Colors
local Theme = Builder.Theme

local CANCEL_ACTION = "Cancel" -- fired when the popup is closed without a button
local DEFAULT_TITLE = "SFF Lighting"
local WIDGET_WIDTH = 400
local WIDGET_HEIGHT = 140
local BUTTON_MIN_WIDTH = 80
local BUTTON_TEXT_PADDING = UDim.new(0, 10)

local DEFAULT_STYLE = {
    Enabled = { BackgroundColor3 = Colors.Button, TextColor3 = Colors.Text },
    Hover = { BackgroundColor3 = Colors.ButtonHover },
}
local ALT_STYLE = {
    Enabled = { BackgroundColor3 = Colors.ButtonAlt, TextColor3 = Colors.Text },
    Hover = { BackgroundColor3 = Colors.ButtonAltSelected },
}

export type PopupOptions = {
    Default: string?,
    Title: string?,
}

local Popup = {}
Popup.__index = Popup

type PopupData = {
    Widget: DockWidgetPluginGui,
    ActionChosen: Signal.Signal<string>,

    _buttons: { Button.Button },
    _connections: { RBXScriptConnection },
    _resolved: boolean,
}

export type Popup = typeof(setmetatable({} :: PopupData, Popup))

local Plugin: Plugin? = nil

function Popup.init(main)
    Plugin = main.getPlugin()
end

-- A rounded text button sized to its text, never narrower than BUTTON_MIN_WIDTH.
local function actionButton(name: string, index: number, isDefault: boolean): TextButton
    return Builder.TextButton({
        Name = name,
        Text = name,
        FontFace = if isDefault then Theme.FontBold else Theme.Font,
        Size = UDim2.fromOffset(0, Theme.RowHeight),
        AutomaticSize = Enum.AutomaticSize.X,
        TextTruncate = Enum.TextTruncate.None,
        BackgroundTransparency = 0,
        LayoutOrder = index,
        Children = {
            Builder.UICorner({}),
            Builder.UIStroke({ ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
            Builder.UISizeConstraint({ MinSize = Vector2.new(BUTTON_MIN_WIDTH, 0) }),
            Builder.UIPadding({
                PaddingTop = UDim.new(),
                PaddingBottom = UDim.new(),
                PaddingLeft = BUTTON_TEXT_PADDING,
                PaddingRight = BUTTON_TEXT_PADDING,
            }),
        },
    })
end

-- Splits new()'s varargs into button names and the trailing options table.
local function parseArgs(...: any): ({ string }, PopupOptions)
    local names: { string } = {}
    local options: PopupOptions = {}
    for i = 1, select("#", ...) do
        local arg = select(i, ...)
        if type(arg) == "string" then
            table.insert(names, arg)
        elseif type(arg) == "table" and i == select("#", ...) then
            options = arg :: PopupOptions
        else
            error(string.format("Popup.new: argument %d must be a button name or a trailing options table", i + 1), 3)
        end
    end
    return names, options
end

function Popup.new(message: string, ...: string | PopupOptions): Popup
    local plugin = Plugin
    assert(plugin, "Popup.init(Main) must be called before Popup.new")

    local names, options = parseArgs(...)
    assert(#names > 0, "Popup.new: at least one button is required")
    if options.Default ~= nil and not table.find(names, options.Default) then
        error(string.format("Popup.new: Default '%s' is not one of the buttons", options.Default), 2)
    end

    local widgetInfo = DockWidgetPluginGuiInfo.new(
        Enum.InitialDockState.Float,
        true, -- Initially enabled
        true, -- Override previous enabled state
        WIDGET_WIDTH,
        WIDGET_HEIGHT,
        WIDGET_WIDTH,
        WIDGET_HEIGHT
    )
    -- Unique id per popup, so several can be open and none reuse saved state.
    local widgetId = "SFFPopup_" .. HttpService:GenerateGUID(false)
    local widget = plugin:CreateDockWidgetPluginGuiAsync(widgetId, widgetInfo)
    widget.Title = options.Title or DEFAULT_TITLE
    widget.Name = widgetId

    local self: Popup = setmetatable({
        Widget = widget,
        ActionChosen = Signal() :: any,

        _buttons = {},
        _connections = {},
        _resolved = false,
    }, Popup)

    -- Body: message row, then the button row, top to bottom.
    local buttonRow = Builder.Frame({
        Name = "Actions",
        Size = UDim2.new(1, 0, 0, Theme.RowHeight),
        LayoutOrder = 2,
        Children = {
            Builder.UIListLayout({
                FillDirection = Enum.FillDirection.Horizontal,
                HorizontalAlignment = Enum.HorizontalAlignment.Right,
            }),
        },
    })

    Builder.Frame({
        Name = "Body",
        Size = UDim2.fromScale(1, 1),
        Children = {
            Builder.UIPadding({
                PaddingTop = Theme.RowSpacing,
                PaddingBottom = Theme.RowSpacing,
                PaddingLeft = Theme.RowSpacing,
                PaddingRight = Theme.RowSpacing,
            }),
            Builder.UIListLayout({ Padding = Theme.RowSpacing }),
            Builder.TextLabel({
                Name = "Message",
                Text = message,
                TextWrapped = true,
                TextTruncate = Enum.TextTruncate.None,
                TextYAlignment = Enum.TextYAlignment.Top,
                FontFace = Builder.Theme.FontBold,
                -- Fills whatever the button row and spacing leave.
                Size = UDim2.new(1, 0, 1, -(Theme.RowHeight + Theme.RowSpacing.Offset)),
                LayoutOrder = 1,
            }),
            buttonRow,
        },
        Parent = widget,
    })

    for i, name in names do
        local style = if name == options.Default then DEFAULT_STYLE else ALT_STYLE
        local button = Button.new(actionButton(name, i, name == options.Default), {
            EnabledStyle = style.Enabled,
            HoverStyle = style.Hover,
        })
        button.Instance.Parent = buttonRow
        button.Click:Connect(function()
            self:_choose(name)
        end)
        table.insert(self._buttons, button)
    end

    -- The X button runs this instead of closing the widget.
    widget:BindToClose(function()
        self:_choose(CANCEL_ACTION)
    end)
    -- Anything else that hides the widget counts as closing it too.
    table.insert(self._connections, widget:GetPropertyChangedSignal("Enabled"):Connect(function()
        if not widget.Enabled then
            self:_choose(CANCEL_ACTION)
        end
    end))

    return self
end

-- Fires ActionChosen once with the action, then tears the popup down.
function Popup._choose(self: Popup, action: string)
    if self._resolved then return end
    self._resolved = true
    self.ActionChosen:Fire(action)
    self:destroy()
end

--[[
    Closes the popup without firing ActionChosen. Normally not needed, as the
    popup destroys itself once an action is chosen.
]]
function Popup.destroy(self: Popup)
    self._resolved = true

    for _, connection in self._connections do
        connection:Disconnect()
    end
    table.clear(self._connections)

    for _, button in self._buttons do
        button:destroy()
    end
    table.clear(self._buttons)

    -- Deferred so handlers started by the final Fire still get to run.
    local actionChosen = self.ActionChosen
    task.defer(function()
        actionChosen:Destroy()
    end)

    self.Widget:Destroy()
end

return Popup
