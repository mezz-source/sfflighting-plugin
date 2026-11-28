local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)
local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)

-- Public interface of the LightingHandler module (see LightingHandler/init.luau).
-- Handles are keyed by tag (usually the zone name).
export type LightingHandler = {
	Handles: { [string]: LightingDataType.Handle },

	init: () -> LightingHandler,

	addHandle: (handleTag: string, handle: LightingDataType.Handle) -> (),
	removeHandle: (handleTag: string) -> (),
	getHandle: (handleTag: string) -> LightingDataType.Handle?,
	buildHandle: (handleTag: string, input: StorageTypes.TableData | BasePart) -> LightingDataType.Handle,
}

return {}
