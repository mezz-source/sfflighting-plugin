local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingDataType = require(script.Parent.Parent.Types.LightingDataType)

-- Applies zone data to the place's lighting (update), or reads the current
-- lighting back into zone data (read): Lighting properties, post effects,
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

-- Section readers ------------------------------------------------------------
-- The inverse of the writers above: each copies what can be told from the
-- current place into `data`. Every field is filled in, so a section whose
-- instance doesn't exist reads the defaults of a fresh one instead.

-- Calls `read` with the existing instance, or with a temporary unparented one
-- of `className` so its default property values can be read
local function withInstance<T>(existing: T?, className: string, read: (T) -> ())
	if existing then
		read(existing)
		return
	end

	local temp = Instance.new(className :: any)
	read((temp :: any) :: T)
	temp:Destroy()
end

local function readBaseLighting(data: { [string]: any })
	data.Brightness = Lighting.Brightness
	data.Ambient = Lighting.Ambient
	data.OutdoorColor = Lighting.OutdoorAmbient
	data.ColorBottom = Lighting.ColorShift_Bottom
	data.ColorTop = Lighting.ColorShift_Top
	data.ClockTime = Lighting.ClockTime
	data.GeographicLatitude = Lighting.GeographicLatitude
	data.DiffuseScale = Lighting.EnvironmentDiffuseScale
	data.SpecularScale = Lighting.EnvironmentSpecularScale
end

local function readAtmosphere(data: { [string]: any })
	withInstance(getAtmosphere(false), "Atmosphere", function(atmosphere: Atmosphere)
		data.AtmosphereColor = atmosphere.Color
		data.AtmosphereDecay = atmosphere.Decay
		data.AtmosphereDensity = atmosphere.Density
		data.AtmosphereOffset = atmosphere.Offset
		data.AtmosphereGlare = atmosphere.Glare
		data.AtmosphereHaze = atmosphere.Haze
	end)
end

-- For toggled effects: a missing effect reads as Use* = false with default values;
-- an existing one reads its Enabled state and values.

local function readColorCorrection(data: { [string]: any })
	local existing = getColorCorrection(false)
	data.UseColorCorrection = existing ~= nil and existing.Enabled
	withInstance(existing, "ColorCorrectionEffect", function(effect: ColorCorrectionEffect)
		data.CCBrightness = effect.Brightness
		data.CCContrast = effect.Contrast
		data.CCSaturation = effect.Saturation
		data.CCTintColor = effect.TintColor
	end)
end

local function readSunRays(data: { [string]: any })
	local existing = getSunRays(false)
	data.UseSunrays = existing ~= nil and existing.Enabled
	withInstance(existing, "SunRaysEffect", function(effect: SunRaysEffect)
		data.SunRaysIntensity = effect.Intensity
		data.SunRaysSpread = effect.Spread
	end)
end

local function readBloom(data: { [string]: any })
	local existing = getBloom(false)
	data.UseBloom = existing ~= nil and existing.Enabled
	withInstance(existing, "BloomEffect", function(effect: BloomEffect)
		data.BloomIntensity = effect.Intensity
		data.BloomSize = effect.Size
		data.BloomThreshold = effect.Threshold
	end)
end

local function readClouds(data: { [string]: any })
	-- Zone data has no cloud toggle, so disabled clouds read as no cover
	local existing = getClouds(false)
	withInstance(existing, "Clouds", function(clouds: Clouds)
		data.CloudCover = if existing and existing.Enabled then clouds.Cover else 0
		data.CloudDensity = clouds.Density
		data.CloudColor = clouds.Color
	end)
end

local function readTerrain(data: { [string]: any })
	local terrain = workspace.Terrain

	data.WaterColor = terrain.WaterColor
	data.WaterWaveSize = terrain.WaterWaveSize
	data.GrassColor = terrain:GetMaterialColor(Enum.Material.Grass)
	data.GroundColor = terrain:GetMaterialColor(Enum.Material.Ground)
end

local function readSky(data: { [string]: any })
	-- Only report a sky name that update() could apply again, i.e. one that
	-- also exists in the sky folder (applied skies keep their source's name).
	-- Blank otherwise, which update() skips.
	data.SkyboxName = ""

	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then return end

	local skyFolder = ReplicatedStorage:FindFirstChild(SKY_FOLDER_NAME)
	local source = skyFolder and skyFolder:FindFirstChild(sky.Name)
	if source and source:IsA("Sky") then
		data.SkyboxName = sky.Name
	end
end

-- Blank values for the fields that can't be told from the place.
-- update() ignores all of them, so they only give the data its full shape.
local BLANK_FIELDS = table.freeze({
	Zone_Name = "",
	Previous_Zone = "",
	TransitionTime = 0,
	MusicName = "",
	Volume = 0,
	UseAdaptiveMusic = false,
	AmbientReverb = "",
	AmbientSound = "",
	SongTitle = "",
	SongAuthor = "",
	FirstPerson = false,
})

-- Public -------------------------------------------------------------------

--[[
	Reads the place's current lighting back into zone data with every field
	set: Lighting properties, post effects, atmosphere, clouds, terrain colors
	and the skybox name. Sections without an instance read its defaults.
	Fields that can't be told from the place (Zone_Name, Previous_Zone,
	TransitionTime, music/song fields, AmbientReverb, AmbientSound and
	FirstPerson) are set to blank values ("", 0 or false).
]]
function Editor.read(): LightingDataType.ZoneData
	local data: { [string]: any } = table.clone(BLANK_FIELDS)

	readBaseLighting(data)
	readAtmosphere(data)
	readColorCorrection(data)
	readSunRays(data)
	readBloom(data)
	readClouds(data)
	readTerrain(data)
	readSky(data)

	-- Catches a field added to AttributeNames without a reader or blank value
	for _, name in LightingDataType.AttributeNames do
		assert(data[name] ~= nil, `[Editor] read() has no value for "{name}"`)
	end

	return (data :: any) :: LightingDataType.ZoneData
end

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
