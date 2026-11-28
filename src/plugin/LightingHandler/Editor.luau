local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)

-- Applies zone data to the place's lighting: Lighting properties, post effects,
-- atmosphere, clouds, terrain colors and the skybox.
-- Only fields present in the data are written; missing fields leave the current value alone.
-- Ignored fields: Zone_Name, Previous_Zone, TransitionTime, music/song fields,
-- AmbientReverb, AmbientSound and FirstPerson.
local Editor = {}

-- Name of the folder in ReplicatedStorage that holds the Sky instances to pick from
local SKY_FOLDER_NAME = "Skys"

-- Instance getters -----------------------------------------------------------
-- Each returns the existing instance, or creates one if `create` is true.

local function getColorCorrection(create: boolean): ColorCorrectionEffect?
	local effect = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if not effect and create then
		effect = Instance.new("ColorCorrectionEffect")
		effect.Parent = Lighting
	end
	return effect
end

local function getSunRays(create: boolean): SunRaysEffect?
	local effect = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if not effect and create then
		effect = Instance.new("SunRaysEffect")
		effect.Parent = Lighting
	end
	return effect
end

local function getBloom(create: boolean): BloomEffect?
	local effect = Lighting:FindFirstChildOfClass("BloomEffect")
	if not effect and create then
		effect = Instance.new("BloomEffect")
		effect.Parent = Lighting
	end
	return effect
end

local function getAtmosphere(create: boolean): Atmosphere?
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere and create then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end
	return atmosphere
end

local function getClouds(create: boolean): Clouds?
	-- Clouds only render when parented to Terrain
	local terrain = workspace.Terrain
	local clouds = terrain:FindFirstChildOfClass("Clouds")
	if not clouds and create then
		clouds = Instance.new("Clouds")
		clouds.Parent = terrain
	end
	return clouds
end

-- Section writers ------------------------------------------------------------

local function updateBaseLighting(data: LightingDataType.ZoneData)
	if data.Brightness ~= nil then Lighting.Brightness = data.Brightness end
	if data.Ambient ~= nil then Lighting.Ambient = data.Ambient end
	if data.OutdoorColor ~= nil then Lighting.OutdoorAmbient = data.OutdoorColor end
	if data.ColorBottom ~= nil then Lighting.ColorShift_Bottom = data.ColorBottom end
	if data.ColorTop ~= nil then Lighting.ColorShift_Top = data.ColorTop end
	if data.ClockTime ~= nil then Lighting.ClockTime = data.ClockTime end
	if data.GeographicLatitude ~= nil then Lighting.GeographicLatitude = data.GeographicLatitude end
	if data.DiffuseScale ~= nil then Lighting.EnvironmentDiffuseScale = data.DiffuseScale end
	if data.SpecularScale ~= nil then Lighting.EnvironmentSpecularScale = data.SpecularScale end
end

local function updateAtmosphere(data: LightingDataType.ZoneData)
	local hasAny = data.AtmosphereColor ~= nil
		or data.AtmosphereDecay ~= nil
		or data.AtmosphereDensity ~= nil
		or data.AtmosphereOffset ~= nil
		or data.AtmosphereGlare ~= nil
		or data.AtmosphereHaze ~= nil
	if not hasAny then return end

	local atmosphere = getAtmosphere(true) :: Atmosphere
	if data.AtmosphereColor ~= nil then atmosphere.Color = data.AtmosphereColor end
	if data.AtmosphereDecay ~= nil then atmosphere.Decay = data.AtmosphereDecay end
	if data.AtmosphereDensity ~= nil then atmosphere.Density = data.AtmosphereDensity end
	if data.AtmosphereOffset ~= nil then atmosphere.Offset = data.AtmosphereOffset end
	if data.AtmosphereGlare ~= nil then atmosphere.Glare = data.AtmosphereGlare end
	if data.AtmosphereHaze ~= nil then atmosphere.Haze = data.AtmosphereHaze end
end

-- For toggled effects: a false Use* flag disables the effect (without creating one
-- if it doesn't exist); true or unset with values present creates/updates it.

local function updateColorCorrection(data: LightingDataType.ZoneData)
	local enabled = data.UseColorCorrection
	if enabled == false then
		local effect = getColorCorrection(false)
		if effect then effect.Enabled = false end
		return
	end

	local hasValues = data.CCBrightness ~= nil
		or data.CCContrast ~= nil
		or data.CCSaturation ~= nil
		or data.CCTintColor ~= nil
	if enabled == nil and not hasValues then return end

	local effect = getColorCorrection(true) :: ColorCorrectionEffect
	effect.Enabled = true
	if data.CCBrightness ~= nil then effect.Brightness = data.CCBrightness end
	if data.CCContrast ~= nil then effect.Contrast = data.CCContrast end
	if data.CCSaturation ~= nil then effect.Saturation = data.CCSaturation end
	if data.CCTintColor ~= nil then effect.TintColor = data.CCTintColor end
end

local function updateSunRays(data: LightingDataType.ZoneData)
	local enabled = data.UseSunrays
	if enabled == false then
		local effect = getSunRays(false)
		if effect then effect.Enabled = false end
		return
	end

	local hasValues = data.SunRaysIntensity ~= nil or data.SunRaysSpread ~= nil
	if enabled == nil and not hasValues then return end

	local effect = getSunRays(true) :: SunRaysEffect
	effect.Enabled = true
	if data.SunRaysIntensity ~= nil then effect.Intensity = data.SunRaysIntensity end
	if data.SunRaysSpread ~= nil then effect.Spread = data.SunRaysSpread end
end

local function updateBloom(data: LightingDataType.ZoneData)
	local enabled = data.UseBloom
	if enabled == false then
		local effect = getBloom(false)
		if effect then effect.Enabled = false end
		return
	end

	local hasValues = data.BloomIntensity ~= nil or data.BloomSize ~= nil or data.BloomThreshold ~= nil
	if enabled == nil and not hasValues then return end

	local effect = getBloom(true) :: BloomEffect
	effect.Enabled = true
	if data.BloomIntensity ~= nil then effect.Intensity = data.BloomIntensity end
	if data.BloomSize ~= nil then effect.Size = data.BloomSize end
	if data.BloomThreshold ~= nil then effect.Threshold = data.BloomThreshold end
end

local function updateClouds(data: LightingDataType.ZoneData)
	local hasAny = data.CloudCover ~= nil or data.CloudDensity ~= nil or data.CloudColor ~= nil
	if not hasAny then return end

	local clouds = getClouds(true) :: Clouds
	clouds.Enabled = true
	if data.CloudCover ~= nil then clouds.Cover = data.CloudCover end
	if data.CloudDensity ~= nil then clouds.Density = data.CloudDensity end
	if data.CloudColor ~= nil then clouds.Color = data.CloudColor end
end

local function updateTerrain(data: LightingDataType.ZoneData)
	local terrain = workspace.Terrain

	-- Water settings are properties on Terrain itself, not material colors
	if data.WaterColor ~= nil then terrain.WaterColor = data.WaterColor end
	if data.WaterWaveSize ~= nil then terrain.WaterWaveSize = data.WaterWaveSize end

	if data.GrassColor ~= nil then terrain:SetMaterialColor(Enum.Material.Grass, data.GrassColor) end
	if data.GroundColor ~= nil then terrain:SetMaterialColor(Enum.Material.Ground, data.GroundColor) end
end

local function updateSky(data: LightingDataType.ZoneData, warnings: { string })
	local skyName = data.SkyboxName
	if skyName == nil or skyName == "" then return end

	local skyFolder = ReplicatedStorage:FindFirstChild(SKY_FOLDER_NAME)
	if not skyFolder then
		table.insert(warnings, `No "{SKY_FOLDER_NAME}" folder in ReplicatedStorage; skipped skybox "{skyName}"`)
		return
	end

	local source = skyFolder:FindFirstChild(skyName)
	if not source or not source:IsA("Sky") then
		table.insert(warnings, `Missing sky: no Sky named "{skyName}" in ReplicatedStorage.{SKY_FOLDER_NAME}; kept the current sky`)
		return
	end

	-- Only one Sky is used by Lighting, so remove every existing one before replacing
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") then
			child:Destroy()
		end
	end

	source:Clone().Parent = Lighting
end

-- Public -------------------------------------------------------------------

--[[
	Writes `data` to Lighting, its effects, Terrain and the sky as one undoable
	change. Returns the warnings collected along the way (e.g. a missing sky),
	empty if everything applied. Nothing is printed; callers decide how to show
	them. Errors if applying fails outright, and the change is cancelled.
]]
function Editor.update(data: LightingDataType.ZoneData): { string }
	local warnings: { string } = {}
	local recording = ChangeHistoryService:TryBeginRecording("Apply zone lighting")

	local ok, err = pcall(function()
		updateBaseLighting(data)
		updateAtmosphere(data)
		updateColorCorrection(data)
		updateSunRays(data)
		updateBloom(data)
		updateClouds(data)
		updateTerrain(data)
		updateSky(data, warnings)
	end)

	if recording then
		ChangeHistoryService:FinishRecording(
			recording,
			if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
		)
	end

	if not ok then
		error(`[Editor] Failed to apply zone lighting: {err}`, 2)
	end

	return warnings
end

return Editor
