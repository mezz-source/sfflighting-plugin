local ServerScriptService = game:GetService("ServerScriptService")
local AssetTypes = require(ServerScriptService.SFFLightingPlugin.Types.AssetTypes)
local Icons = {}

local ToolBar: AssetTypes.ContentList = {
    ["Enabled"] = Content.fromAssetId(114766051216449),
    ["Disabled"] = Content.fromAssetId(80510199659615)
}

local PresetIcons: AssetTypes.ContentList = {
    ["DataOnly"] = Content.fromAssetId(71949624433912),
    ["Zone"] = Content.fromAssetId(385134056)
}

Icons.PresetIcons = PresetIcons
Icons.ToolBar = ToolBar

return Icons 