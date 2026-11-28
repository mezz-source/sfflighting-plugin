local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)
local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)
local PluginStorageTypes = require(script.Parent.Parent.Types.PluginStorageTypes)

-- Public interface of the LightingHandler module (see LightingHandler/init.luau).
-- Handles are keyed by tag (usually the zone name).
export type LightingHandler = {
	Handles: { [string]: LightingDataType.Handle },
	IMPORTED_PREFIX: string,
	Editor: {
		-- Writes zone data to Lighting as one undoable change and returns the
		-- warnings collected (e.g. a missing sky). Errors on failure.
		update: (data: LightingDataType.ZoneData) -> { string },
		-- Reads the place's current lighting into partial zone data (no zone
		-- name, transition, music, sounds or first person fields)
		read: () -> LightingDataType.ZoneData,
	},

	init: (storage: PluginStorageTypes.PluginStorage) -> LightingHandler,
	refresh: () -> (),

	addHandle: (handleTag: string, handle: LightingDataType.Handle) -> (),
	removeHandle: (handleTag: string) -> (),
	getHandle: (handleTag: string) -> LightingDataType.Handle?,
	getHandles: () -> { [string]: LightingDataType.Handle },
	getPresetTag: (presetName: string) -> string,
	getPresetPath: (handleTag: string) -> StorageTypes.Path?,
	isImportedPreset: (handleTag: string) -> boolean,
	buildHandle: (handleTag: string, input: StorageTypes.TableData | BasePart) -> LightingDataType.Handle,

	-- Imports / exports return (ok, result); on failure result is an error message
	importFromPart: (part: BasePart) -> (boolean, LightingDataType.ZoneData | string),
	importFromLighting: () -> (boolean, LightingDataType.ZoneData | string),
	exportToPart: (zoneData: LightingDataType.ZoneData, part: BasePart) -> (boolean, string?),
	exportToFile: (zoneData: LightingDataType.ZoneData, presetName: string) -> (boolean, string?),
	deletePreset: (handleTag: string) -> (boolean, string?),
}

return {}
