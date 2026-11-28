
local ROOT_SERVICE = game:GetService("ServerStorage")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local StorageTypes = require(script.Parent.Types.StorageTypes)
local SourceWriter = require(script.Parent.Util.SourceWriter)
local PathLocation = require(script.Parent.Util.PathLocation)
local PluginStorageTypes = require(script.Parent.Types.PluginStorageTypes)

local ROOT_NAME = "SFFLightingStorage"

local PluginStorage = {}
PluginStorage.__index = PluginStorage

local function getRootFolder(): Folder?
    return ROOT_SERVICE:FindFirstChild(ROOT_NAME) :: Folder?
end

local function rootFolderExists(): boolean
    return getRootFolder() ~= nil
end

local function setupRootFolder()
    local existing = getRootFolder()
    if existing then return end

    local root = Instance.new("Folder")
    root.Name = ROOT_NAME
    root.Parent = ROOT_SERVICE
end

-- Root-relative lookups (paths are relative to ServerStorage.SFFLightingStorage)

local function dirExists(path: StorageTypes.Path): boolean
    local root = getRootFolder()
    return root ~= nil and PathLocation.dirExists(root, path)
end

local function fileExists(path: StorageTypes.Path): boolean
    local root = getRootFolder()
    return root ~= nil and PathLocation.fileExists(root, path)
end

local function getStorageFolder(path: StorageTypes.Path): Folder?
    local root = getRootFolder()
    if not root then return nil end
    return PathLocation.findDirectory(root, path) :: Folder?
end

local function storageFolderExists(path: StorageTypes.Path): boolean
    return getStorageFolder(path) ~= nil
end

local function makeStorageFolder(path: StorageTypes.Path): Folder?
    local root = getRootFolder()
    if not root then return nil end
    return PathLocation.makeDirectory(root, path) :: Folder
end

function PluginStorage.init(): PluginStorageTypes.PluginStorage
    if not rootFolderExists() then
        setupRootFolder()
    end

    return (PluginStorage :: any) :: PluginStorageTypes.PluginStorage
end

-- Root-level queries, usable before any storage object exists
PluginStorage.dirExists = dirExists
PluginStorage.fileExists = fileExists
PluginStorage.storageExists = storageFolderExists

function PluginStorage.newStorage(path: StorageTypes.Path): StorageTypes.StorageFolder?
    assert(getRootFolder(), "Storage root does not exist")

    local folder = getStorageFolder(path) or makeStorageFolder(path)
    assert(folder, "Could not create storage folder")

    local self = setmetatable({}, PluginStorage)
    self.folder = folder
    return self
end

-- Storage-relative lookups (paths are relative to this storage's folder)

function PluginStorage:DirExists(path: StorageTypes.Path): boolean
    return PathLocation.dirExists(self.folder, path)
end

function PluginStorage:FileExists(path: StorageTypes.Path): boolean
    return PathLocation.fileExists(self.folder, path)
end

function PluginStorage:Exists(path: StorageTypes.Path): boolean
    return PathLocation.exists(self.folder, path)
end

function PluginStorage:GetDirectory(path: StorageTypes.Path): Folder?
    return PathLocation.findDirectory(self.folder, path) :: Folder?
end

function PluginStorage:GetFile(path: StorageTypes.Path): ModuleScript?
    return PathLocation.findFile(self.folder, path)
end

function PluginStorage:MakeDirectory(path: StorageTypes.Path): Folder
    return PathLocation.makeDirectory(self.folder, path) :: Folder
end

function PluginStorage:List(path: StorageTypes.Path?): { PathLocation.Entry }?
    return PathLocation.list(self.folder, path or "")
end

function PluginStorage:Index(path: StorageTypes.Path?): { PathLocation.Entry }?
    return PathLocation.index(self.folder, path)
end

-- Data files are ModuleScripts whose source returns a table literal.

-- Serializes `content` into the ModuleScript at `path` (as `return { ... }`),
-- creating it and any missing parent directories. Overwrites existing files.
function PluginStorage:WriteTable(path: StorageTypes.Path, content: StorageTypes.TableData): StorageTypes.WriteResult
    local ok, result = pcall(function()
        local parentPath, name = PathLocation.parent(path)
        if not name then
            error(`"{path}" is not a file path`, 0)
        end

        local existing = PathLocation.findFile(self.folder, path)
        local parent = existing and existing.Parent or PathLocation.makeDirectory(self.folder, parentPath)
        SourceWriter.writeModule(parent :: Instance, name, content, existing)
    end)

    if not ok then
        local message = `Failed to write "{path}": {result}`
        warn(`[PluginStorage] {message}`)
        return { ok = false, message = message }
    end
    return { ok = true }
end

-- Removes the ModuleScript at `path` as an undoable change. Folders are left in place.
-- The file is unparented rather than destroyed so Ctrl+Z can bring it back.
function PluginStorage:RemoveFile(path: StorageTypes.Path): StorageTypes.WriteResult
    local file = PathLocation.findFile(self.folder, path)
    if not file then
        return { ok = false, message = `"{path}" does not exist` }
    end

    local recording = ChangeHistoryService:TryBeginRecording(`Remove "{path}"`)
    local ok, err = pcall(function()
        file.Parent = nil
    end)
    if recording then
        ChangeHistoryService:FinishRecording(
            recording,
            if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
        )
    end

    if not ok then
        local message = `Failed to remove "{path}": {err}`
        warn(`[PluginStorage] {message}`)
        return { ok = false, message = message }
    end
    return { ok = true }
end

-- Requires the ModuleScript at `path` and returns its table.
-- require() caches by instance, so a fresh clone is required each time to
-- pick up source edits made after the first read.
function PluginStorage:GetTable(path: StorageTypes.Path): StorageTypes.TableData?
    local file = PathLocation.findFile(self.folder, path)
    if not file then return nil end

    local clone = file:Clone()
    local ok, result = pcall(require, clone)
    clone:Destroy()

    if not ok then
        warn(`[PluginStorage] Failed to require "{path}": {result}`)
        return nil
    end
    if type(result) ~= "table" then
        warn(`[PluginStorage] "{path}" did not return a table`)
        return nil
    end
    return result
end

return PluginStorage
