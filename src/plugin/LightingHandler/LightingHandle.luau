local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)
local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)
local LightingHandle = {}
LightingHandle.__index = LightingHandle

-- Internal shape: the public Handle methods plus the backing data
type HandleInternal = LightingDataType.Handle & { data: LightingDataType.ZoneData }

local function getValidData(data: StorageTypes.FieldList | {}): LightingDataType.ZoneData?
    local validData = {}

    for name, value in pairs(data) do
        -- Only accept valid value types
        if not table.find(StorageTypes.ValidValueTypes, typeof(value)) then
            continue
        end

        -- Only accept valid attribute names
        if not table.find(LightingDataType.AttributeNames, name) then
            continue
        end

        validData[name] = value
    end

    local count = 0
    for _ in validData do count+=1 end
    if count == 0 then return nil end

    return validData
end

local function partAttributesToData(part: BasePart): LightingDataType.ZoneData?
    return getValidData(part:GetAttributes())
end

function LightingHandle.fromZonePart(part: BasePart): LightingDataType.Handle
    local data = partAttributesToData(part)
    assert(data, "Could not get lighting data from part " .. part.Name)
    return (setmetatable({ data = data, Source = LightingDataType.HandleSourceEnum.Part }, LightingHandle) :: any) :: LightingDataType.Handle
end

function LightingHandle.fromData(data: StorageTypes.TableData): LightingDataType.Handle
    local validData = getValidData(data)
    assert(validData, `Could not get lighting data from provided data: {data}`)
    return (setmetatable({ data = validData, Source = LightingDataType.HandleSourceEnum.Data }, LightingHandle) :: any) :: LightingDataType.Handle
end

function LightingHandle.Get(self: HandleInternal, fieldName: string): StorageTypes.ValidValues?
    return self.data[fieldName]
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