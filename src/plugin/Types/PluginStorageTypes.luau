local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)

-- Public interface of the PluginStorage module (see PluginStorage/init.luau).
-- Root-level queries resolve against ServerStorage.SFFLightingStorage; per-folder
-- access goes through the StorageFolder objects returned by newStorage.
export type PluginStorage = {
	init: () -> PluginStorage,

	dirExists: (path: StorageTypes.Path) -> boolean,
	fileExists: (path: StorageTypes.Path) -> boolean,
	storageExists: (path: StorageTypes.Path) -> boolean,

	newStorage: (path: StorageTypes.Path) -> StorageTypes.StorageFolder?,
}

return {}
