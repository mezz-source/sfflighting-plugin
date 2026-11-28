local AssetTypes = require(script.Parent.Parent.Types.AssetTypes)
local Icons = {}

local Toolbar: AssetTypes.ContentList = {
    ["Enabled"] = Content.fromAssetId(114766051216449),
    ["Disabled"] = Content.fromAssetId(80510199659615)
}

local PresetIcons: AssetTypes.ContentList = {
    ["DataOnly"] = Content.fromAssetId(71949624433912),
    ["Zone"] = Content.fromAssetId(385134055)
}

Icons.PresetIcons = PresetIcons
Icons.Toolbar = Toolbar

return Icons 