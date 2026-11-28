--[[
    PathLocation

    Resolves slash-separated paths against an Instance tree.

    Conventions:
      - Directories are Folders.
      - Files are ModuleScripts.
      - Paths are relative to whatever root Instance is passed in,
        e.g. "presets/sunset" or "/presets/sunset/" (leading/trailing
        slashes are ignored, backslashes are treated as slashes).
      - The empty path "" (or "/") refers to the root itself.
      - "." and ".." segments, and empty segments ("a//b"), are invalid.
]]

local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)

type Path = StorageTypes.Path

local DIRECTORY_CLASS = "Folder"
local FILE_CLASS = "ModuleScript"

local PathLocation = {}

export type Entry = StorageTypes.Entry

-- Splits a path into its segments. Errors on malformed paths.
function PathLocation.split(path: Path): { string }
    local cleaned = string.gsub(path, "\\", "/")
    cleaned = string.gsub(cleaned, "^/+", "")
    cleaned = string.gsub(cleaned, "/+$", "")

    local segments = {}
    if cleaned == "" then
        return segments
    end

    for segment in string.gmatch(cleaned .. "/", "(.-)/") do
        if segment == "" then
            error(`Invalid path "{path}": empty segment`, 2)
        elseif segment == "." or segment == ".." then
            error(`Invalid path "{path}": relative segments are not supported`, 2)
        end
        table.insert(segments, segment)
    end

    return segments
end

-- Returns true if the path parses cleanly.
function PathLocation.isValid(path: Path): boolean
    return (pcall(PathLocation.split, path))
end

-- Returns the canonical form of a path ("a/b/c").
function PathLocation.normalize(path: Path): Path
    return table.concat(PathLocation.split(path), "/")
end

-- Joins path pieces into one normalized path.
function PathLocation.join(...: Path): Path
    local segments = {}
    for _, piece in { ... } do
        for _, segment in PathLocation.split(piece) do
            table.insert(segments, segment)
        end
    end
    return table.concat(segments, "/")
end

-- Splits a path into (parentPath, name). The root has no name.
function PathLocation.parent(path: Path): (Path, string?)
    local segments = PathLocation.split(path)
    local name = table.remove(segments)
    return table.concat(segments, "/"), name
end

-- Finds a direct child matching both name and class, so a Folder and a
-- ModuleScript sharing a name never get confused.
local function findChild(parent: Instance, name: string, className: string): Instance?
    for _, child in parent:GetChildren() do
        if child.Name == name and child.ClassName == className then
            return child
        end
    end
    return nil
end

local function walkDirectories(root: Instance, segments: { string }, count: number): Instance?
    local current = root
    for i = 1, count do
        local nextDir = findChild(current, segments[i], DIRECTORY_CLASS)
        if not nextDir then
            return nil
        end
        current = nextDir
    end
    return current
end

-- Returns the Folder at `path`, or the root itself for an empty path.
function PathLocation.findDirectory(root: Instance, path: Path): Instance?
    local segments = PathLocation.split(path)
    return walkDirectories(root, segments, #segments)
end

-- Returns the ModuleScript at `path`.
function PathLocation.findFile(root: Instance, path: Path): ModuleScript?
    local segments = PathLocation.split(path)
    local count = #segments
    if count == 0 then
        return nil
    end

    local dir = walkDirectories(root, segments, count - 1)
    if not dir then
        return nil
    end

    local file = findChild(dir, segments[count], FILE_CLASS)
    return file :: ModuleScript?
end

-- Returns whatever lives at `path`: a directory, a file, or nil.
-- If both a Folder and a ModuleScript share the final name, the directory wins.
function PathLocation.resolve(root: Instance, path: Path): (Instance?, ("directory" | "file")?)
    local dir = PathLocation.findDirectory(root, path)
    if dir then
        return dir, "directory"
    end
    local file = PathLocation.findFile(root, path)
    if file then
        return file, "file"
    end
    return nil, nil
end

function PathLocation.dirExists(root: Instance, path: Path): boolean
    return PathLocation.findDirectory(root, path) ~= nil
end

function PathLocation.fileExists(root: Instance, path: Path): boolean
    return PathLocation.findFile(root, path) ~= nil
end

function PathLocation.exists(root: Instance, path: Path): boolean
    return (PathLocation.resolve(root, path)) ~= nil
end

-- Creates every missing Folder along `path` and returns the last one.
function PathLocation.makeDirectory(root: Instance, path: Path): Instance
    local current = root
    for _, segment in PathLocation.split(path) do
        local nextDir = findChild(current, segment, DIRECTORY_CLASS)
        if not nextDir then
            local folder = Instance.new("Folder")
            folder.Name = segment
            folder.Parent = current
            nextDir = folder
        end
        current = nextDir :: Instance
    end
    return current
end

-- Lists the direct children of the directory at `path`.
-- Instances that are neither Folders nor ModuleScripts are ignored.
-- Returns nil if the directory does not exist.
function PathLocation.list(root: Instance, path: Path): { Entry }?
    local dir = PathLocation.findDirectory(root, path)
    if not dir then
        return nil
    end

    local base = PathLocation.normalize(path)
    local entries: { Entry } = {}
    for _, child in dir:GetChildren() do
        local kind: ("directory" | "file")? = if child.ClassName == DIRECTORY_CLASS
            then "directory"
            elseif child.ClassName == FILE_CLASS then "file"
            else nil

        if kind then
            table.insert(entries, {
                name = child.Name,
                path = if base == "" then child.Name else `{base}/{child.Name}`,
                kind = kind,
                instance = child,
            })
        end
    end

    table.sort(entries, function(a, b)
        if a.kind ~= b.kind then
            return a.kind == "directory"
        end
        return a.name < b.name
    end)

    return entries
end

-- Recursively indexes everything under `path` (depth-first, directories
-- before their contents). Returns nil if the directory does not exist.
function PathLocation.index(root: Instance, path: Path?): { Entry }?
    local start = path or ""
    local top = PathLocation.list(root, start)
    if not top then
        return nil
    end

    local result: { Entry } = {}
    local function visit(entries: { Entry })
        for _, entry in entries do
            table.insert(result, entry)
            if entry.kind == "directory" then
                visit(PathLocation.list(root, entry.path) or {})
            end
        end
    end
    visit(top)

    return result
end

return PathLocation
