local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)
local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)

-- Validation and attribute reading for zone lighting data.
-- Shared by LightingHandle (building handles) and LightingHandler (imports/exports)
-- so parts and files are read the exact same way.
local ZoneData = {}

-- Keeps only known attribute names with valid value types.
-- Returns nil if nothing valid is left.
function ZoneData.validate(data: StorageTypes.FieldList | {}): LightingDataType.ZoneData?
    local validData = {}
    local count = 0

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
        count += 1
    end

    if count == 0 then return nil end

    return (validData :: any) :: LightingDataType.ZoneData
end

-- Reads a zone part's attributes into validated zone data
function ZoneData.fromPart(part: BasePart): LightingDataType.ZoneData?
    return ZoneData.validate(part:GetAttributes())
end

-- Comparison -----------------------------------------------------------------

-- Whether two field values count as the same. Values of different types never
-- match. Roblox datatypes (Color3, Vector3, CFrame, ...) compare by value with ==.
function ZoneData.valuesEqual(a: any, b: any): boolean
    if typeof(a) ~= typeof(b) then return false end
    return a == b
end

-- Names of every field whose value differs between `original` and `current`,
-- including fields added to or removed from `current`. Sorted by name.
function ZoneData.getChangedFields(original: LightingDataType.ZoneData, current: LightingDataType.ZoneData): { string }
    local a = original :: { [string]: any }
    local b = current :: { [string]: any }
    local changed: { string } = {}

    for name, value in a do
        if not ZoneData.valuesEqual(value, b[name]) then
            table.insert(changed, name)
        end
    end
    -- Fields only in `current` (the loop above already covered shared names)
    for name in b do
        if a[name] == nil then
            table.insert(changed, name)
        end
    end

    table.sort(changed)
    return changed
end

-- Whether `current` differs from `original` in any field. Stops at the first difference.
function ZoneData.isModified(original: LightingDataType.ZoneData, current: LightingDataType.ZoneData): boolean
    local a = original :: { [string]: any }
    local b = current :: { [string]: any }

    for name, value in a do
        if not ZoneData.valuesEqual(value, b[name]) then return true end
    end
    for name in b do
        if a[name] == nil then return true end
    end
    return false
end

return ZoneData
