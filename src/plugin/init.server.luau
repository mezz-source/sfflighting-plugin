assert(plugin, "Script must be ran as a plugin")
-- local toolbar = plugin:CreateToolbar("SFF Tools")
-- local toggleButton = toolbar:CreateButton(
-- 	"ToggleWidget",
-- 	"Open or close the widget",
-- 	""
-- )

-- local widgetInfo = DockWidgetPluginGuiInfo.new(
-- 	Enum.InitialDockState.Float, -- Initial dock state
-- 	false, -- Initially enabled
-- 	false, -- Override previous enabled state
-- 	250, -- Default width
-- 	200, -- Default height
-- 	150, -- Minimum width
-- 	150  -- Minimum height
-- )

-- local widget = plugin:CreateDockWidgetPluginGuiAsync("MyCustomWidget", widgetInfo)
-- widget.Title = "My Widget"

-- toggleButton.Click:Connect(function()
-- 	widget.Enabled = not widget.Enabled
-- end)
