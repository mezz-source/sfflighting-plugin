local StorageTypes = {}
export type Path = string
export type TableData = { [any]: any }
export type WriteResult = { ok: boolean, message: string? }

-- i ripped these from all the valid attribute types
export type ValidValues = 
Vector3 |
Color3 |
number |
boolean |
CFrame |
Instance |
string |
UDim |
UDim2 |
BrickColor |
Vector2 |
NumberSequence |
ColorSequence |
NumberRange |
Rect |
Font 

StorageTypes.ValidValueTypes = table.freeze({
    "Vector3",
    "Color3",
    "number",
    "boolean",
    "CFrame",
    "Instance",
    "string",
    "UDim",
    "UDim2",
    "BrickColor",
    "Vector2",
    "NumberSequence",
    "ColorSequence",
    "NumberRange",
    "Rect",
    "Font",
})

export type FieldList = {[string]: ValidValues}

export type Entry = {
    name: string,
    path: Path,
    kind: "directory" | "file",
    instance: Instance,
}

export type StorageFolder = {
    folder: Folder,

    DirExists: (self: StorageFolder, path: Path) -> boolean,
    FileExists: (self: StorageFolder, path: Path) -> boolean,
    Exists: (self: StorageFolder, path: Path) -> boolean,
    GetDirectory: (self: StorageFolder, path: Path) -> Folder?,
    GetFile: (self: StorageFolder, path: Path) -> ModuleScript?,
    MakeDirectory: (self: StorageFolder, path: Path) -> Folder,
    List: (self: StorageFolder, path: Path?) -> { Entry }?,
    Index: (self: StorageFolder, path: Path?) -> { Entry }?,

    WriteTable: (self: StorageFolder, path: Path, content: TableData) -> WriteResult,
    GetTable: (self: StorageFolder, path: Path) -> TableData?,
    RemoveFile: (self: StorageFolder, path: Path) -> WriteResult,
}

return StorageTypes