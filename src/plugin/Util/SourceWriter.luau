-- stub
return {}


-- example
--[[[

local ServerStorage = game:GetService("ServerStorage")

local newModule = Instance.new("ModuleScript")
newModule.Name = "GeneratedConfig"

newModule.Source = [[
local Config = {
	MaxPlayers = 10,
	MapName = "Arena",
	Enabled = true
}

return Config
]]

-- newModule.Parent = ServerStorage
