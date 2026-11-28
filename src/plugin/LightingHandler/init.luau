local CollectionService = game:GetService("CollectionService")

local LightingHandle = require(script.LightingHandle)
local ZoneData = require(script.ZoneData)
local Editor = require(script.Editor)
local StorageTypes = require(script.Parent.Types.StorageTypes)
local LightingDataType = require(script.Parent.Types.LightingDataType)
local LightingHandlerTypes = require(script.Parent.Types.LightingHandlerTypes)
local PluginStorageTypes = require(script.Parent.Types.PluginStorageTypes)
local PathLocation = require(script.Parent.Util.PathLocation)

-- Storage path (relative to the plugin storage root) holding saved preset data modules
local PRESET_SAVE_PATH = "Presets"
-- CollectionService tag marking parts that can be zone candidates
local ZONE_TAG = "Zone_Changer"
-- File name prefix for presets created by importing a part
local IMPORTED_PREFIX = "imported_"

local LightingHandler = {}
LightingHandler.Handles = {} :: { [string]: LightingDataType.Handle }
-- Applies zone data to the place's Lighting (see Editor.luau)
LightingHandler.Editor = Editor
LightingHandler.IMPORTED_PREFIX = IMPORTED_PREFIX

local PresetStorage: StorageTypes.StorageFolder? = nil
-- Handle tag -> file path within Presets, for every preset file found by the last refresh
local PresetPaths: { [string]: StorageTypes.Path } = {}

local function getZoneCandidates(): {[string]: BasePart}
    local candidates = {}

    local function loadIfValid(zonePart: Instance)
        if not zonePart:IsA("BasePart") then return end
        local hasReferencePart = zonePart:GetAttribute("ReferencePart")
        if hasReferencePart then return end
        local zoneName = zonePart:GetAttribute("Zone_Name")
        if type(zoneName) ~= "string" then return end
        -- Generally they're shouldn't be duplicate zones, but you never know
        if candidates[zoneName] then return end
        candidates[zoneName] = zonePart
    end

    -- Queried on every call so zones tagged/untagged since init are picked up
    for _, part in CollectionService:GetTagged(ZONE_TAG) do
        loadIfValid(part)
    end

    return candidates
end

-- Returns every data module under the preset save path, keyed by its handle tag
-- ("Presets/<path within Presets>") so preset tags can't collide with zone names.
local function getPresetCandidates(): {[string]: StorageTypes.TableData}
    local candidates = {}
    if not PresetStorage then return candidates end

    for _, entry in PresetStorage:Index() or {} do
        if entry.kind ~= "file" then continue end
        local data = PresetStorage:GetTable(entry.path)
        if data then
            local handleTag = LightingHandler.getPresetTag(entry.path)
            candidates[handleTag] = data
            PresetPaths[handleTag] = entry.path
        end
    end

    return candidates
end

-- Handle tag a preset file gets when refresh() picks it up ("Presets/<presetName>")
function LightingHandler.getPresetTag(presetName: string): string
    return PathLocation.join(PRESET_SAVE_PATH, presetName)
end

-- File path within Presets/ of the preset file behind `handleTag`, or nil if it isn't one
function LightingHandler.getPresetPath(handleTag: string): StorageTypes.Path?
    return PresetPaths[handleTag]
end

-- Whether `handleTag` belongs to a preset file created by importing a part
function LightingHandler.isImportedPreset(handleTag: string): boolean
    local path = PresetPaths[handleTag]
    if not path then return false end
    local _, name = PathLocation.parent(path)
    return name ~= nil and string.sub(name, 1, #IMPORTED_PREFIX) == IMPORTED_PREFIX
end

-- Builds a handle without letting one bad zone/file abort the whole refresh
local function tryBuildHandle(handleTag: string, input: StorageTypes.TableData | BasePart)
    local ok, err = pcall(LightingHandler.buildHandle, handleTag, input)
    if not ok then
        warn(`[LightingHandler] Skipped "{handleTag}": {err}`)
    end
end

function LightingHandler.init(storage: PluginStorageTypes.PluginStorage): LightingHandlerTypes.LightingHandler
    -- newStorage reuses the Presets folder, or creates it if it doesn't exist yet
    PresetStorage = storage.newStorage(PRESET_SAVE_PATH)
    assert(PresetStorage, `Could not initialize "{PRESET_SAVE_PATH}" storage`)
    LightingHandler.refresh()

    return (LightingHandler :: any) :: LightingHandlerTypes.LightingHandler
end

-- Clears all handles and rebuilds them from the current zone parts and saved presets.
-- Handles added manually through addHandle are dropped.
function LightingHandler.refresh()
    table.clear(LightingHandler.Handles)
    table.clear(PresetPaths)

    for zoneName, part in getZoneCandidates() do
        -- Zones with names and not reference parts will be read as valid zone data
        tryBuildHandle(zoneName, part)
    end

    for handleTag, data in getPresetCandidates() do
        tryBuildHandle(handleTag, data)
    end
end

function LightingHandler.addHandle(handleTag: string, handle: LightingDataType.Handle)
    LightingHandler.Handles[handleTag] = handle
end

function LightingHandler.removeHandle(handleTag: string)
    LightingHandler.Handles[handleTag] = nil
end

function LightingHandler.getHandle(handleTag: string): LightingDataType.Handle?
    return LightingHandler.Handles[handleTag]
end

-- Returns a shallow copy of every loaded handle, keyed by tag
function LightingHandler.getHandles(): { [string]: LightingDataType.Handle }
    return table.clone(LightingHandler.Handles)
end

function LightingHandler.buildHandle(handleTag: string, input: StorageTypes.TableData | BasePart): LightingDataType.Handle
    local handle: LightingDataType.Handle
    if typeof(input) == "table" then
        handle = LightingHandle.fromData(input)
    else
        handle = LightingHandle.fromZonePart(input)
    end

    assert(handle, "No handle could be made")

    LightingHandler.addHandle(handleTag, handle)

    return handle
end

-- Imports / exports ---------------------------------------------------------
-- All return (ok, result): on failure, result is a message describing what went wrong.

-- Reads a part's attributes into zone data, the same way zone handles are built
function LightingHandler.importFromPart(part: BasePart): (boolean, LightingDataType.ZoneData | string)
    local ok, result = pcall(ZoneData.fromPart, part)
    if not ok then
        return false, `Failed to read attributes from "{part:GetFullName()}": {result}`
    end
    if not result then
        return false, `"{part:GetFullName()}" has no valid lighting attributes`
    end
    return true, result
end

-- Reads the place's current lighting into partial zone data through the Editor.
-- The result has no Zone_Name; callers must fill one in before saving.
function LightingHandler.importFromLighting(): (boolean, LightingDataType.ZoneData | string)
    local ok, result = pcall(Editor.read)
    if not ok then
        return false, `Failed to read the current lighting: {result}`
    end
    return true, result
end

-- Sets each valid field of `zoneData` as an attribute on `part`
function LightingHandler.exportToPart(zoneData: LightingDataType.ZoneData, part: BasePart): (boolean, string?)
    local validData = ZoneData.validate(zoneData :: any)
    if not validData then
        return false, "No valid lighting data to export"
    end

    local ok, err = pcall(function()
        for name, value in validData :: any do
            part:SetAttribute(name, value)
        end
    end)
    if not ok then
        return false, `Failed to export to "{part:GetFullName()}": {err}`
    end
    return true, nil
end

-- Writes `zoneData` into the preset file `presetName` under Presets/ (overwrites existing)
function LightingHandler.exportToFile(zoneData: LightingDataType.ZoneData, presetName: string): (boolean, string?)
    if not PresetStorage then
        return false, "LightingHandler has not been initialized"
    end

    local validData = ZoneData.validate(zoneData :: any)
    if not validData then
        return false, "No valid lighting data to export"
    end

    local result = PresetStorage:WriteTable(presetName, validData :: any)
    return result.ok, result.message
end

-- Deletes the preset file behind `handleTag` and drops its handle.
-- Only presets loaded from files can be deleted; zone parts are never touched.
function LightingHandler.deletePreset(handleTag: string): (boolean, string?)
    if not PresetStorage then
        return false, "LightingHandler has not been initialized"
    end

    local path = PresetPaths[handleTag]
    if not path then
        return false, `"{handleTag}" is not a preset file`
    end

    local result = PresetStorage:RemoveFile(path)
    if result.ok then
        PresetPaths[handleTag] = nil
        LightingHandler.removeHandle(handleTag)
    end
    return result.ok, result.message
end

return LightingHandler
