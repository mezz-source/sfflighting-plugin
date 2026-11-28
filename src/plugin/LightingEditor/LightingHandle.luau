local ServerScriptService = game:GetService("ServerScriptService")
local LightingDataType = require(ServerScriptService.SFFLightingPlugin.Types.LightingDataType)
local StorageTypes = require(ServerScriptService.SFFLightingPlugin.Types.StorageTypes)
local LightingHandle = {}
LightingHandle.__index = LightingHandle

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

function LightingHandle.fromZonePart(part: BasePart)
    local self = setmetatable({}, LightingHandle)
    self.data = partAttributesToData(part)
    assert(self.data, "Could not get lighting data from part " .. part.Name)
    return self
end

function LightingHandle.fromData(data: StorageTypes.TableData)
    local self = setmetatable({}, LightingHandle)
    self.data = getValidData(data)
    assert(self.data, `Could not get lighting data from provided data: {data}`)
    return self
end

function LightingHandle:Get(fieldName: string): StorageTypes.ValidValues?
    return self.data[fieldName]
end

function LightingHandle:GetAll(): LightingDataType.ZoneData
    return table.clone(self.data)
end

function LightingHandle:Update(data: StorageTypes.FieldList)
    for key, value in pairs(data) do
        self.data[key] = value
    end
end

function LightingHandle:FieldExists(fieldName: string): boolean
    -- TODO: instance fields are a bit tricky
    --       you need to check the typeof Instance. there's a distinction between having a instance attribute and
    --       whether its set to anything. calling :Get() on a valid instance attr will be the extended check
    return self.data[fieldName] ~= nil
end

function LightingHandle:UpdateField(fieldName: string, value: StorageTypes.ValidValues)
    self.data[fieldName] = value
end

return LightingHandle