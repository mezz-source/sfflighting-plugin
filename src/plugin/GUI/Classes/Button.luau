--!strict
--[[
    Button
    Wraps an existing TextButton with signals, an enabled/disabled state,
    state-based styling and cursor handling.

    Usage:
        local save = Button.new(Builder.TextButton({ Text = "Save" }), {
            Enabled = false,
            DisabledStyle = { TextColor3 = Builder.Theme.Colors.DimmedText },
        })
        save.Click:Connect(function() ... end)
        save:setEnabled(true)

    Signals:
        MouseEnter / MouseLeave fire whatever the state.
        Click fires only while the button is enabled.

    Styles are props tables applied through Builder.apply, so themed colors
    stay bound. EnabledStyle is always applied first; HoverStyle (while
    enabled and hovered) or DisabledStyle is layered on top of it.

    Cursor: hovering an enabled button shows the pointing hand, hovering a
    disabled one shows the forbidden cursor. Leaving restores the default.
]]

local Builder = require(script.Parent.Parent.Builder)
local CursorChanger = require(script.Parent.Parent.Parent.Util.CursorChanger)
local Signal = require(script.Parent.Parent.Parent.Util.Signal)

local Colors = Builder.Theme.Colors

export type ButtonStyle = { [string]: any }

export type ButtonOptions = {
    Enabled: boolean?, -- starting state, default true
    EnabledStyle: ButtonStyle?,
    HoverStyle: ButtonStyle?,
    DisabledStyle: ButtonStyle?,
}

local DEFAULT_ENABLED_STYLE: ButtonStyle = {
    BackgroundColor3 = Colors.Button,
    TextColor3 = Colors.Text,
}

local DEFAULT_HOVER_STYLE: ButtonStyle = {
    BackgroundColor3 = Colors.ButtonHover,
}

local DEFAULT_DISABLED_STYLE: ButtonStyle = {
    BackgroundColor3 = Colors.ButtonDisabled,
    TextColor3 = Colors.DimmedText,
}

local Button = {}
Button.__index = Button

type ButtonData = {
    Instance: TextButton,

    MouseEnter: Signal.Signal<()>,
    MouseLeave: Signal.Signal<()>,
    Click: Signal.Signal<()>,

    _enabled: boolean,
    _hovered: boolean,
    _enabledStyle: ButtonStyle,
    _hoverStyle: ButtonStyle,
    _disabledStyle: ButtonStyle,
    _connections: { RBXScriptConnection },
}

export type Button = typeof(setmetatable({} :: ButtonData, Button))

-- The button whose cursor is currently shown. MouseEnter on a new button can
-- fire before MouseLeave on the old one, so only the owner may reset it.
local cursorOwner: Button? = nil

local function releaseCursor(button: Button)
    if cursorOwner == button then
        cursorOwner = nil
        CursorChanger.setDefaultIcon()
    end
end

function Button.new(instance: TextButton, options: ButtonOptions?): Button
    local opts: ButtonOptions = options or {}

    local self: Button = setmetatable({
        Instance = instance,

        MouseEnter = Signal() :: any,
        MouseLeave = Signal() :: any,
        Click = Signal() :: any,

        _enabled = if opts.Enabled == nil then true else opts.Enabled,
        _hovered = false,
        _enabledStyle = opts.EnabledStyle or DEFAULT_ENABLED_STYLE,
        _hoverStyle = opts.HoverStyle or DEFAULT_HOVER_STYLE,
        _disabledStyle = opts.DisabledStyle or DEFAULT_DISABLED_STYLE,
        _connections = {},
    }, Button)

    -- Hover/press visuals are handled by the styles, not the engine.
    instance.AutoButtonColor = false

    table.insert(self._connections, instance.MouseEnter:Connect(function()
        self._hovered = true
        self:_refresh()
        self.MouseEnter:Fire()
    end))
    table.insert(self._connections, instance.MouseLeave:Connect(function()
        self._hovered = false
        self:_refresh()
        releaseCursor(self)
        self.MouseLeave:Fire()
    end))
    table.insert(self._connections, instance.Activated:Connect(function()
        if self._enabled then
            self.Click:Fire()
        end
    end))

    self:_refresh()
    return self
end

-- Applies the style and cursor for the current enabled/hovered state.
function Button._refresh(self: Button)
    Builder.apply(self.Instance, self._enabledStyle)
    if not self._enabled then
        Builder.apply(self.Instance, self._disabledStyle)
    elseif self._hovered then
        Builder.apply(self.Instance, self._hoverStyle)
    end

    if self._hovered then
        cursorOwner = self
        if self._enabled then
            CursorChanger.setDefaultIcon()
        else
            CursorChanger.forbidden()
        end
    end
end

function Button.setEnabled(self: Button, enabled: boolean)
    if self._enabled == enabled then return end
    self._enabled = enabled
    self:_refresh()
end

function Button.enable(self: Button)
    self:setEnabled(true)
end

function Button.disable(self: Button)
    self:setEnabled(false)
end

function Button.isEnabled(self: Button): boolean
    return self._enabled
end

-- Disconnects everything, restores the cursor if hovered and destroys the instance.
function Button.destroy(self: Button)
    for _, connection in self._connections do
        connection:Disconnect()
    end
    table.clear(self._connections)

    self._hovered = false
    releaseCursor(self)

    self.MouseEnter:Destroy()
    self.MouseLeave:Destroy()
    self.Click:Destroy()
    self.Instance:Destroy()
end

return Button
