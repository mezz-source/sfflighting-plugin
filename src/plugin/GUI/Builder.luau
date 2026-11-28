--!strict
--[[
    Builder
    Creates GUI instances from property tables, filling in theme defaults.

    Backgrounds are transparent by default so the DockWidget's native Studio
    background shows through. Colors that should follow Studio's light/dark
    theme are given as Builder.themed(...) values and refresh on theme change.

    Usage:
        local frame = Builder.Frame({
            Size = UDim2.fromScale(1, 1),
            Parent = widget,
            Children = {
                Builder.UIListLayout({}),
                Builder.TextLabel({ Text = "Hello" }),
            },
            Events = {
                MouseEnter = function() ... end,
            },
            Attributes = { PresetId = "abc" },
        })

    Builder icons (glyphs from the BuilderIcons font, written by name):
        Builder.IconLabel({ Text = "studio" })              -- whole label is a glyph
        Builder.TextLabel({ Text = "I love " .. Builder.icon("studio") })
        Builder.TextLabel({ Text = Builder.withIcons("Save :cloud: to :studio:") })
    Text containing icon markup turns on RichText automatically.

    Special keys (not instance properties):
        Children   : { Instance }               parented to the new instance
        Events     : { [signalName]: callback } connected on the new instance
        Attributes : { [name]: value }          set via SetAttribute
    Parent is always applied last, after properties and children.
]]

local Builder = {}

------------------------------------------------------------------------------
-- Theme
------------------------------------------------------------------------------

export type ThemedColor = {
    Color: Enum.StudioStyleGuideColor,
    Modifier: Enum.StudioStyleGuideModifier?,
}

local ThemedColorMeta = { __type = "ThemedColor" }

--[[
    Returns a value that resolves to the current Studio theme color for the
    given style guide color and keeps the property in sync when the theme changes.
]]
function Builder.themed(color: Enum.StudioStyleGuideColor, modifier: Enum.StudioStyleGuideModifier?): ThemedColor
    return setmetatable({ Color = color, Modifier = modifier }, ThemedColorMeta) :: any
end

local function isThemedColor(value: any): boolean
    return type(value) == "table" and getmetatable(value) == ThemedColorMeta
end

local ICON_FONT_FAMILY = "rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json"

local Theme = {
    IconFontFamily = ICON_FONT_FAMILY,
    IconFont = Font.new(ICON_FONT_FAMILY),
    Font = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Regular),
    FontBold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
    TextSize = 14,
    HeaderTextSize = 16,

    Padding = UDim.new(0, 6),
    Spacing = UDim.new(0, 4),
    RowSpacing = UDim.new(0, 8), -- gap between top-level rows of a widget body
    RowHeight = 24,
    CornerRadius = UDim.new(0, 4),
    ScrollBarThickness = 6,

    Colors = {
        Text = Builder.themed(Enum.StudioStyleGuideColor.MainText),
        DimmedText = Builder.themed(Enum.StudioStyleGuideColor.DimmedText),
        Background = Builder.themed(Enum.StudioStyleGuideColor.MainBackground),
        InputBackground = Builder.themed(Enum.StudioStyleGuideColor.InputFieldBackground),
        SelectedText = Builder.themed(Enum.StudioStyleGuideColor.MainText, Enum.StudioStyleGuideModifier.Selected),
        ButtonAlt = Builder.themed(Enum.StudioStyleGuideColor.Button, Enum.StudioStyleGuideModifier.Hover),
        ButtonAltSelected = Builder.themed(Enum.StudioStyleGuideColor.Button, Enum.StudioStyleGuideModifier.Selected),
        Button = Builder.themed(Enum.StudioStyleGuideColor.MainButton),
        ButtonHover = Builder.themed(Enum.StudioStyleGuideColor.MainButton, Enum.StudioStyleGuideModifier.Hover),
        ButtonDisabled = Builder.themed(Enum.StudioStyleGuideColor.Button, Enum.StudioStyleGuideModifier.Disabled),
        Border = Builder.themed(Enum.StudioStyleGuideColor.Border),
        ScrollBar = Builder.themed(Enum.StudioStyleGuideColor.ScrollBar),
        Accent = Builder.themed(Enum.StudioStyleGuideColor.MainButton),
        Note = Builder.themed(Enum.StudioStyleGuideColor.LinkText), -- blue, for informational callouts
        Warning = Builder.themed(Enum.StudioStyleGuideColor.WarningText), -- orange, for warning callouts
        Error = Builder.themed(Enum.StudioStyleGuideColor.ErrorText), -- red, for error callouts
    },
}

Builder.Theme = Theme

local function getStudioTheme(): StudioTheme
    return settings().Studio.Theme :: StudioTheme
end

local function resolveThemedColor(value: ThemedColor): Color3
    return getStudioTheme():GetColor(value.Color, value.Modifier)
end

------------------------------------------------------------------------------
-- Theme bindings (keeps themed properties in sync with Studio theme changes)
------------------------------------------------------------------------------

-- Weak keys so destroyed, unreferenced instances drop out on their own.
local boundInstances: { [Instance]: { [string]: ThemedColor } } = setmetatable({}, { __mode = "k" }) :: any
local themeConnection: RBXScriptConnection? = nil

local function refreshThemedColors()
    for instance, props in boundInstances do
        for prop, value in props do
            (instance :: any)[prop] = resolveThemedColor(value)
        end
    end
end

local function bindThemedColor(instance: Instance, prop: string, value: ThemedColor)
    local props = boundInstances[instance]
    if not props then
        props = {}
        boundInstances[instance] = props
    end
    props[prop] = value

    if not themeConnection then
        themeConnection = settings().Studio.ThemeChanged:Connect(refreshThemedColors)
    end
end

-- Disconnects the theme listener. Call from plugin.Unloading.
function Builder.cleanup()
    if themeConnection then
        themeConnection:Disconnect()
        themeConnection = nil
    end
    table.clear(boundInstances)
end

------------------------------------------------------------------------------
-- Defaults
------------------------------------------------------------------------------

type Props = { [string]: any }

local GuiObjectDefaults: Props = {
    BackgroundTransparency = 1,
    BackgroundColor3 = Theme.Colors.Background,
    BorderSizePixel = 0,
}

local TextDefaults: Props = {
    FontFace = Theme.Font,
    TextSize = Theme.TextSize,
    TextColor3 = Theme.Colors.Text,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Center,
    TextTruncate = Enum.TextTruncate.AtEnd,
}

local function merge(...: Props): Props
    local result = {}
    for _, source in { ... } do
        for k, v in source do
            result[k] = v
        end
    end
    return result
end

-- Per-class defaults, applied on top of GuiObjectDefaults for GuiObjects.
local ClassDefaults: { [string]: Props } = {
    Frame = {},
    ScrollingFrame = {
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = Theme.ScrollBarThickness,
        ScrollBarImageColor3 = Theme.Colors.ScrollBar,
    },
    TextLabel = TextDefaults,
    TextButton = merge(TextDefaults, {
        AutoButtonColor = false,
        TextXAlignment = Enum.TextXAlignment.Center,
    }),
    TextBox = merge(TextDefaults, {
        ClearTextOnFocus = false,
        PlaceholderColor3 = Theme.Colors.DimmedText,
    }),
    ImageLabel = {
        ScaleType = Enum.ScaleType.Fit,
    },
    ImageButton = {
        ScaleType = Enum.ScaleType.Fit,
        AutoButtonColor = false,
    },
    UIListLayout = {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = Theme.Spacing,
    },
    UIGridLayout = {
        SortOrder = Enum.SortOrder.LayoutOrder,
        CellPadding = UDim2.new(Theme.Spacing, Theme.Spacing),
    },
    UIPadding = {
        PaddingTop = Theme.Padding,
        PaddingBottom = Theme.Padding,
        PaddingLeft = Theme.Padding,
        PaddingRight = Theme.Padding,
    },
    UICorner = {
        CornerRadius = Theme.CornerRadius,
    },
    UIStroke = {
        Color = Theme.Colors.Border,
        Thickness = 1,
    },
}

Builder.ClassDefaults = ClassDefaults

------------------------------------------------------------------------------
-- Core
------------------------------------------------------------------------------

local SPECIAL_KEYS = {
    Parent = true,
    Children = true,
    Events = true,
    Attributes = true,
}

local function setProperty(instance: Instance, prop: string, value: any)
    -- Icon markup only renders as rich text.
    if prop == "Text" and type(value) == "string" and string.find(value, ICON_FONT_FAMILY, 1, true) then
        (instance :: any).RichText = true
    end

    local resolved = value
    if isThemedColor(value) then
        resolved = resolveThemedColor(value)
        bindThemedColor(instance, prop, value)
    elseif boundInstances[instance] then
        -- An explicit non-themed value overrides a themed default.
        boundInstances[instance][prop] = nil
    end

    local ok, err = pcall(function()
        (instance :: any)[prop] = resolved
    end)
    if not ok then
        error(string.format("Builder: failed to set %s.%s: %s", instance.ClassName, prop, tostring(err)), 4)
    end
end

local function applyProps(instance: Instance, props: Props)
    for prop, value in props do
        if not SPECIAL_KEYS[prop] then
            setProperty(instance, prop, value)
        end
    end
end

-- Handles Attributes, Events, Children, then Parent (always last).
local function applySpecial(instance: Instance, props: Props)
    local attributes = props.Attributes
    if attributes then
        for name, value in attributes do
            instance:SetAttribute(name, value)
        end
    end

    local events = props.Events
    if events then
        for signalName, callback in events do
            local ok, signal = pcall(function()
                return (instance :: any)[signalName]
            end)
            if not ok or typeof(signal) ~= "RBXScriptSignal" then
                error(string.format("Builder: %s has no event '%s'", instance.ClassName, tostring(signalName)), 3)
            end
            signal:Connect(callback)
        end
    end

    local children = props.Children
    if children then
        for _, child in children do
            child.Parent = instance
        end
    end

    if props.Parent then
        instance.Parent = props.Parent
    end
end

--[[
    Creates an instance of className, applies theme defaults, then props.
    Parent is set last.
]]
function Builder.new(className: string, props: Props?): Instance
    local instance = Instance.new(className)
    local given: Props = props or {}

    if instance:IsA("GuiObject") then
        applyProps(instance, GuiObjectDefaults)
    end
    local defaults = ClassDefaults[className]
    if defaults then
        applyProps(instance, defaults)
    end

    applyProps(instance, given)

    applySpecial(instance, given)

    return instance
end

--[[
    Applies props (and Children/Events/Attributes) to an existing instance
    without applying defaults.
]]
function Builder.apply<T>(instance: T & Instance, props: Props): T
    applyProps(instance, props)
    applySpecial(instance, props)
    return instance
end

------------------------------------------------------------------------------
-- Builder icons
------------------------------------------------------------------------------

--[[
    Returns rich text that renders the named BuilderIcons glyph(s), e.g.
    Builder.icon("studio") or Builder.icon("youtube twitch"). Names are font
    ligatures, so several can be given with or without spaces between them
    (spaces show as gaps). Names are listed at
    https://voxlenox.github.io/RobloxBuilderIconList/
]]
function Builder.icon(names: string): string
    return string.format('<font family="%s">%s</font>', ICON_FONT_FAMILY, names)
end

--[[
    Replaces :name: tokens with icon markup, e.g.
    Builder.withIcons("I love :studio:"). Only names made of letters, digits
    and dashes match. The rest of the text is passed through unchanged, so
    escape any literal <, > or & yourself (rich text is turned on).
]]
function Builder.withIcons(text: string): string
    return (string.gsub(text, ":([%w%-]+):", Builder.icon))
end

------------------------------------------------------------------------------
-- Typed shortcuts
------------------------------------------------------------------------------

function Builder.Frame(props: Props?): Frame
    return Builder.new("Frame", props) :: Frame
end

function Builder.ScrollingFrame(props: Props?): ScrollingFrame
    return Builder.new("ScrollingFrame", props) :: ScrollingFrame
end

function Builder.TextLabel(props: Props?): TextLabel
    return Builder.new("TextLabel", props) :: TextLabel
end

-- A TextLabel whose Text is one or more icon names drawn in the icon font.
function Builder.IconLabel(props: Props?): TextLabel
    return Builder.new("TextLabel", merge({
        FontFace = Theme.IconFont,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
    }, props or {})) :: TextLabel
end

function Builder.TextButton(props: Props?): TextButton
    return Builder.new("TextButton", props) :: TextButton
end

function Builder.TextBox(props: Props?): TextBox
    return Builder.new("TextBox", props) :: TextBox
end

function Builder.ImageLabel(props: Props?): ImageLabel
    return Builder.new("ImageLabel", props) :: ImageLabel
end

function Builder.ImageButton(props: Props?): ImageButton
    return Builder.new("ImageButton", props) :: ImageButton
end

function Builder.UIListLayout(props: Props?): UIListLayout
    return Builder.new("UIListLayout", props) :: UIListLayout
end

function Builder.UIGridLayout(props: Props?): UIGridLayout
    return Builder.new("UIGridLayout", props) :: UIGridLayout
end

function Builder.UIPadding(props: Props?): UIPadding
    return Builder.new("UIPadding", props) :: UIPadding
end

function Builder.UICorner(props: Props?): UICorner
    return Builder.new("UICorner", props) :: UICorner
end

function Builder.UIStroke(props: Props?): UIStroke
    return Builder.new("UIStroke", props) :: UIStroke
end

function Builder.UISizeConstraint(props: Props?): UISizeConstraint
    return Builder.new("UISizeConstraint", props) :: UISizeConstraint
end

return Builder
