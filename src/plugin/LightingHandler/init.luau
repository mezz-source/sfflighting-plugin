local LightingHandle = require(script.LightingHandle)
local StorageTypes = require(script.Parent.Types.StorageTypes)
local LightingDataType = require(script.Parent.Types.LightingDataType)
local LightingHandlerTypes = require(script.Parent.Types.LightingHandlerTypes)
local LightingHandler = {}
LightingHandler.Handles = {}

local TransitionTriggers = workspace:FindFirstChild("TransitionTriggers", true)
local ZoneTriggers = workspace:FindFirstChild("ZoneTriggers", true)

local function getZoneCandidates(): {[string]: BasePart}
    local candidates = {}
    local seen = {}

    local function loadIfValid(zonePart: BasePart)
        local hasReferencePart = zonePart:GetAttribute("ReferencePart")
        if hasReferencePart then return end
        local zoneName = zonePart:GetAttribute("Zone_Name")
        if not zoneName then return end
        if seen[zoneName] then return end
        -- Generally they're shouldn't be duplicate zones, but you never know
        candidates[zoneName] = zonePart
        seen[zoneName] = true
    end

    if TransitionTriggers then
        for _, part in ipairs(TransitionTriggers:GetChildren()) do
            loadIfValid(part)
        end
    end

    if ZoneTriggers then
        for _, part in ipairs(ZoneTriggers:GetChildren()) do
            loadIfValid(part)
        end
    end

    return candidates
end 

function LightingHandler.init(): LightingHandlerTypes.LightingHandler
    table.clear(LightingHandler.Handles)

    for zoneName, part in pairs(getZoneCandidates()) do
        -- Zones with names and not reference parts will be read as valid zone data
        LightingHandler.buildHandle(zoneName, part)
    end

    return (LightingHandler :: any) :: LightingHandlerTypes.LightingHandler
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

return LightingHandler