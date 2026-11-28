local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)
-- Zone attribute names and the ZoneData type live in a shared module in the place
local ZoneTypeInfo = require(ReplicatedStorage.SharedTypes.ZoneTypeInfo)

local LightingDataTypes = {}

LightingDataTypes.AttributeNames = ZoneTypeInfo.AttributeNames

export type ZoneData = ZoneTypeInfo.ZoneData

LightingDataTypes.HandleSourceEnum = table.freeze({
	Data = "Data",
	Part = "Part"
})

-- Where a handle's data originally came from: a saved table or a zone part's attributes
export type HandleSource = "Data" | "Part"

-- Public interface of a LightingHandle (see LightingHandler/LightingHandle.luau).
-- Only the usable methods and its source are exposed; the backing data stays internal.
export type Handle = {
	Source: HandleSource,
	SourcePart: BasePart?,

	Get: (self: Handle, fieldName: string) -> StorageTypes.ValidValues?,
	GetAll: (self: Handle) -> ZoneData,
	GetSourcePart: (self: Handle) -> BasePart?,
	Update: (self: Handle, data: StorageTypes.FieldList) -> (),
	FieldExists: (self: Handle, fieldName: string) -> boolean,
	UpdateField: (self: Handle, fieldName: string, value: StorageTypes.ValidValues) -> (),
}

return LightingDataTypes