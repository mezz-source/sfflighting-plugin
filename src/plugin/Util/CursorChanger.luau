--[[
	CursorChanger

	Swaps the Studio mouse cursor between the built-in system cursors.
	Call CursorChanger.init(Main) once from Main.init before using it.

	rbxasset://SystemCursors/Arrow	Default clicking and selection.
	rbxasset://SystemCursors/PointingHand	Hovering over an active link/button.
	rbxasset://SystemCursors/OpenHand	Hovering over a draggable item.
	rbxasset://SystemCursors/ClosedHand	Dragging an item.
	rbxasset://SystemCursors/IBeam	Hovering in a text field.
	rbxasset://SystemCursors/SizeNS	Hovering over a vertical resize handle.
	rbxasset://SystemCursors/SizeEW	Hovering over a horizontal resize handle.
	rbxasset://SystemCursors/SizeNESW	Hovering over a corner resize handle.
	rbxasset://SystemCursors/SizeNWSE	Hovering over a corner resize handle.
	rbxasset://SystemCursors/SizeAll	Hovering over a multi-direction resize handle.
	rbxasset://SystemCursors/SplitNS	Hovering over a vertical "split" handle.
	rbxasset://SystemCursors/SplitEW	Hovering over a horizontal "split" handle.
	rbxasset://SystemCursors/Forbidden	Hovering over a locked/forbidden item.
	rbxasset://SystemCursors/Wait	Indicating an action is in progress.
	rbxasset://SystemCursors/Busy	Indicating the system is busy.
	rbxasset://SystemCursors/Cross	Hovering over a pinpoint selection area.
]]

local CursorChanger = {}

local BASE_URI = "rbxasset://SystemCursors/"
local DEFAULT_ICON = "" -- empty string restores Studio's own cursor

export type IconName =
	"Arrow"
	| "PointingHand"
	| "OpenHand"
	| "ClosedHand"
	| "IBeam"
	| "SizeNS"
	| "SizeEW"
	| "SizeNESW"
	| "SizeNWSE"
	| "SizeAll"
	| "SplitNS"
	| "SplitEW"
	| "Forbidden"
	| "Wait"
	| "Busy"
	| "Cross"

local Plugin: Plugin? = nil
local Mouse: PluginMouse? = nil

local function getMouse(): PluginMouse?
	if Mouse then
		return Mouse
	end
	if not Plugin then
		warn("CursorChanger used before init")
		return nil
	end
	Mouse = Plugin:GetMouse()
	return Mouse
end

local function setRawIcon(icon: string)
	local mouse = getMouse()
	if not mouse then
		return
	end
	mouse.Icon = icon
end

-- Sets the cursor to one of the system cursors by name.
function CursorChanger.changeIcon(cursorName: IconName)
	setRawIcon(BASE_URI .. cursorName)
end

-- Restores Studio's default cursor.
function CursorChanger.setDefaultIcon()
	setRawIcon(DEFAULT_ICON)
end

-- Returns the cursor name currently set, or nil if it's the default.
function CursorChanger.getIcon(): IconName?
	local mouse = getMouse()
	if not mouse or mouse.Icon == DEFAULT_ICON then
		return nil
	end
	local name = string.match(mouse.Icon, "^rbxasset://SystemCursors/(.+)$")
	return name :: IconName?
end

-- Common shortcuts
function CursorChanger.arrow()
	CursorChanger.changeIcon("Arrow")
end

function CursorChanger.pointingHand()
	CursorChanger.changeIcon("PointingHand")
end

function CursorChanger.openHand()
	CursorChanger.changeIcon("OpenHand")
end

function CursorChanger.closedHand()
	CursorChanger.changeIcon("ClosedHand")
end

function CursorChanger.iBeam()
	CursorChanger.changeIcon("IBeam")
end

function CursorChanger.forbidden()
	CursorChanger.changeIcon("Forbidden")
end

function CursorChanger.wait()
	CursorChanger.changeIcon("Wait")
end

function CursorChanger.busy()
	CursorChanger.changeIcon("Busy")
end

-- Shows the busy cursor while `callback` runs, then restores the previous one.
function CursorChanger.whileBusy<A..., R...>(callback: (A...) -> R..., ...: A...): R...
	local previous = CursorChanger.getIcon()
	CursorChanger.busy()
	local result = table.pack(pcall(callback, ...))
	if previous then
		CursorChanger.changeIcon(previous)
	else
		CursorChanger.setDefaultIcon()
	end
	if not result[1] then
		error(result[2], 0)
	end
	return table.unpack(result, 2, result.n)
end

function CursorChanger.init(main: { getPlugin: () -> Plugin })
	Plugin = main.getPlugin()
	Mouse = nil
end

return CursorChanger
