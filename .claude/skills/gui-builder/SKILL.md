---
name: gui-builder
description: How to build plugin GUI in sfflighting with the Builder module (src/plugin/GUI/Builder.luau). Use when creating or editing any GUI code under src/plugin/GUI, such as PresetGui, FieldFactory, PresetFactory or the Button/Popup classes, or when adding a theme value, class default or new instance type to Builder.
---

# Building GUI with Builder

All plugin GUI is created through `src/plugin/GUI/Builder.luau`. Do not call `Instance.new` for GUI objects directly. The builder applies theme defaults (transparent backgrounds, Studio fonts, colors that follow the theme) that hand-made instances would miss.

Read `Builder.luau` before changing it. It is the source of truth if this file and the code disagree.

## Requiring it

| From | Path |
|---|---|
| `src/plugin/GUI/*.luau` | `require(script.Parent.Builder)` |
| `src/plugin/GUI/Classes/*.luau` | `require(script.Parent.Parent.Builder)` |

## Core API

- `Builder.<Class>(props?)` returns a typed instance. Use these shortcuts over `Builder.new` so the type checker knows the class. Shortcuts exist for Frame, ScrollingFrame, TextLabel, TextButton, TextBox, ImageLabel, ImageButton, UIListLayout, UIGridLayout, UIPadding, UICorner, UIStroke and UISizeConstraint.
- `Builder.new(className, props?)` handles any other class and returns `Instance`. Cast the result (`:: ViewportFrame`) where needed.
- `Builder.apply(instance, props)` sets props on an existing instance (for example a `DockWidgetPluginGui`) without applying defaults.
- `Builder.themed(Enum.StudioStyleGuideColor.X, modifier?)` returns a color that follows Studio's light/dark theme.
- `Builder.Theme` holds fonts, sizes, spacing and `Colors.*` (ready-made themed colors).
- `Builder.ClassDefaults` holds the per-class default tables.
- Builder icons (BuilderIcons font glyphs, written by name, see https://voxlenox.github.io/RobloxBuilderIconList/): `Builder.IconLabel({ Text = "studio" })` for a label that is only icons, `Builder.icon("youtube twitch")` for inline rich-text markup, `Builder.withIcons("I love :studio:")` to swap `:name:` tokens. Any `Text` containing icon markup gets `RichText = true` automatically. The font is `Builder.Theme.IconFont`.
- `Builder.cleanup()` disconnects the theme listener. It must be called from `plugin.Unloading`, once, in the plugin entry point.

Props tables take instance properties plus four special keys:

| Key | Value | Behaviour |
|---|---|---|
| `Children` | `{ Instance }` | Parented to the new instance |
| `Events` | `{ [signalName]: callback }` | Connected on the new instance |
| `Attributes` | `{ [name]: value }` | Set with `SetAttribute` |
| `Parent` | `Instance` | Always applied last |

Order of application: GuiObject base defaults, class defaults, your props, Attributes, Events, Children, Parent.

## Patterns

### Nest declaratively

Build a subtree in one expression. Children are built first and parented in, and the root is parented last, so the tree is complete before it reaches the widget.

```lua
local root = Builder.Frame({
    Name = "PresetList",
    Size = UDim2.fromScale(1, 1),
    Parent = widget,
    Children = {
        Builder.UIPadding({}),
        Builder.UIListLayout({}),
        Builder.TextLabel({
            Name = "Header",
            Text = "Presets",
            FontFace = Builder.Theme.FontBold,
            TextSize = Builder.Theme.HeaderTextSize,
            Size = UDim2.new(1, 0, 0, 24),
            LayoutOrder = 0,
        }),
    },
})
```

Empty tables like `Builder.UIPadding({})` pick up theme padding and spacing. Pass only what differs from the theme.

### Generate repeated UI from data

The project rule is that anything with many instances (preset buttons, property fields) is generated from data, not written out by hand. Write one function that turns a data entry into a props table and loop over the data:

```lua
local function presetRow(preset, index: number): Frame
    return Builder.Frame({
        Name = preset.Name,
        Size = UDim2.new(1, 0, 0, 28),
        LayoutOrder = index,
        Attributes = { PresetId = preset.Id },
        Children = {
            Builder.UIListLayout({ FillDirection = Enum.FillDirection.Horizontal }),
            Builder.ImageLabel({ Image = preset.Icon, Size = UDim2.fromOffset(20, 20) }),
            Builder.TextLabel({ Text = preset.Name, Size = UDim2.new(1, -24, 1, 0) }),
        },
    })
end

for i, preset in presets do
    presetRow(preset, i).Parent = list
end
```

- Set `LayoutOrder` from the data index, because the layout sorts by `LayoutOrder`.
- Store identifiers in `Attributes` rather than encoding them in `Name`.
- Keep the row function free of side effects other than building, so it can be reused for refreshes.

### Events vs. signal-based classes

- `Events` suits one-off wiring on a single instance, such as a toolbar or close button.
- For repeated interactive items (preset buttons, fields), follow the project rule: use the lightweight signal-based classes in `GUI/Classes` built on `Util/Signal.luau`. Build the visuals with Builder inside the class and fire the class's Signal from one connection. Don't attach a closure per item through `Events` when a shared handler or signal would do.
- Connections made through `Events` are not returned. They end when the instance is destroyed. If you need to disconnect early, connect manually after building.

### Theming

- Never hardcode a `Color3` for text, borders, backgrounds or scrollbars. Use `Builder.Theme.Colors.*` or `Builder.themed(...)` so the UI follows Studio's light/dark switch.
- Backgrounds default to `BackgroundTransparency = 1`. To show a surface (an input field, a hovered button), set `BackgroundTransparency = 0` and a themed `BackgroundColor3`, such as `Builder.Theme.Colors.InputBackground`.
- Setting a plain `Color3` on a property removes its theme binding. That property then stays fixed when the theme changes. Do this only on purpose, such as for a lighting color swatch that shows a preset's actual color.
- To change a themed color at runtime (for example a hover state), assign through `Builder.apply(button, { BackgroundColor3 = Builder.Theme.Colors.ButtonHover })` rather than setting the property directly. That keeps the binding correct.

## Extending Builder

- **New shared value** (size, spacing, color): add it to `Theme` and reference it from defaults and callers. Don't scatter literals.
- **New class default**: add an entry to `ClassDefaults`. Text classes merge `TextDefaults`. GuiObjects already get the base defaults automatically.
- **New typed shortcut**: add a one-line function next to the others, returning `Builder.new("Class", props) :: Class`.
- **Overrides**: callers can override any default, but cannot reset one to `nil`, because Lua drops `nil` keys from tables. If that is needed, add a sentinel such as `Builder.None` to `Builder.luau` and handle it in `setProperty`, rather than working around it in callers.
- Keep Builder generic. Feature-specific components (preset rows, field editors) belong in `PresetFactory`, `FieldFactory` or `GUI/Classes`, not in Builder.

## Checks after editing

1. Type-check (Git Bash, from the project root):
   ```
   G="$APPDATA/Code/User/globalStorage/johnnymorganz.luau-lsp"
   rojo sourcemap default.project.json --output "<scratchpad>/sourcemap.json"
   luau-lsp analyze --definitions="$G/globalTypes.PluginSecurity.d.luau" --sourcemap="<scratchpad>/sourcemap.json" --flag:LuauSolverV2=true src/plugin
   ```
   Builder is `--!strict`. Props are typed `{ [string]: any }`, so misspelled property names are **not** caught by the checker. They fail at runtime with `Builder: failed to set <Class>.<Prop>`.
2. When Roblox Studio is connected, reload the plugin and open the widget. Switch Studio between light and dark theme and confirm text and borders update.
