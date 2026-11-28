local PluginStorage = require(script.Parent.PluginStorage)
local PresetGui = require(script.Parent.GUI.PresetGui)
local Popup = require(script.Parent.GUI.Classes.Popup)
local LightingHandler = require(script.Parent.LightingHandler)
local PluginStorageTypes = require(script.Parent.Types.PluginStorageTypes)
local LightingHandlerTypes = require(script.Parent.Types.LightingHandlerTypes)
local CursorChanger = require(script.Parent.Util.CursorChanger)
local Main = {}
local Plugin = nil

local function initToolBar()
    local toolbar = Plugin:CreateToolbar("SFF Tools")
    return toolbar
end

function Main.init(plugin: Plugin)    
    Plugin = plugin

    -- assert(plugin, "Must be required as a plugin")
    CursorChanger.init(Main)
    Main.toolBar = initToolBar()
    Main.Storage = PluginStorage.init()
    -- Storage must exist first: the handler loads saved presets from it
    Main.LightingHandler = LightingHandler.init(Main.Storage)
    Popup.init(Main)
    PresetGui.init(Main)

    print("INIT PRESET GUI", Main)
    PresetGui.new()
end

function Main.getPlugin(): Plugin
    return Plugin
end

function Main.getToolbar(): PluginToolbar
    return Main.toolBar
end

function Main.getStorage(): PluginStorageTypes.PluginStorage
    return Main.Storage
end

function Main.getLightingHandler(): LightingHandlerTypes.LightingHandler
    return Main.LightingHandler
end

return Main