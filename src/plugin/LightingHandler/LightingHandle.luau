local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)
local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)
local ZoneData = require(script.Parent.ZoneData)
local LightingHandle = {}
LightingHandle.__index = LightingHandle

-- Internal shape: the public Handle methods plus the backing data
type HandleInternal = LightingDataType.Handle & { data: LightingDataType.ZoneData }

function LightingHandle.fromZonePart(part: BasePart): LightingDataType.Handle
    local data = ZoneData.fromPart(part)
    assert(data, "Could not get lighting data from part " .. part.Name)
    return (setmetatable({ data = data, Source = LightingDataType.HandleSourceEnum.Part, SourcePart = part }, LightingHandle) :: any) :: LightingDataType.Handle
end

function LightingHandle.fromData(data: StorageTypes.TableData): LightingDataType.Handle
    local validData = ZoneData.validate(data)
    assert(validData, `Could not get lighting data from provided data: {data}`)
    return (setmetatable({ data = validData, Source = LightingDataType.HandleSourceEnum.Data }, LightingHandle) :: any) :: LightingDataType.Handle
end

function LightingHandle.Get(self: HandleInternal, fieldName: string): StorageTypes.ValidValues?
    return self.data[fieldName]
end

function LightingHandle.GetSourcePart(self: HandleInternal): BasePart?
    return self.SourcePart
end

function LightingHandle.GetAll(self: HandleInternal): LightingDataType.ZoneData
    return table.clone(self.data)
end

function LightingHandle.Update(self: HandleInternal, data: StorageTypes.FieldList)
    for key, value in pairs(data) do
        self.data[key] = value
    end
end

function LightingHandle.FieldExists(self: HandleInternal, fieldName: string): boolean
    -- TODO: instance fields are a bit tricky
    --       you need to check the typeof Instance. there's a distinction between having a instance attribute and
    --       whether its set to anything. calling :Get() on a valid instance attr will be the extended check
    return self.data[fieldName] ~= nil
end

function LightingHandle.UpdateField(self: HandleInternal, fieldName: string, value: StorageTypes.ValidValues)
    self.data[fieldName] = value
end

return LightingHandle