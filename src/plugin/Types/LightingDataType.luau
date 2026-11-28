local StorageTypes = require(script.Parent.Parent.Types.StorageTypes)
local LightingDataTypes = {}

LightingDataTypes.AttributeNames = table.freeze({
	"Zone_Name",
	"Previous_Zone",
	"Brightness",
	"Ambient",
	"ColorBottom",
	"ColorTop",
	"OutdoorColor",
	"ClockTime",
	"GeographicLatitude",
	"AtmosphereColor",
	"AtmosphereDecay",
	"AtmosphereDensity",
	"AtmosphereOffset",
	"AtmosphereGlare",
	"AtmosphereHaze",
	"UseColorCorrection",
	"CCBrightness",
	"CCContrast",
	"CCSaturation",
	"CCTintColor",
	"UseSunrays",
	"SunRaysIntensity",
	"SunRaysSpread",
	"UseBloom",
	"BloomIntensity",
	"BloomSize",
	"BloomThreshold",
	"CloudCover",
	"CloudDensity",
	"CloudColor",
	"GrassColor",
	"GroundColor",
	"WaterColor",
	"WaterWaveSize",
	"TransitionTime",
	"MusicName",
	"Volume",
	"UseAdaptiveMusic",
	"SkyboxName",
	"DiffuseScale",
	"SpecularScale",
	"AmbientReverb",
	"AmbientSound",
	"SongTitle",
	"SongAuthor",
	"FirstPerson",
})

export type ZoneData = {
	Zone_Name			: string,   -- Display name of the zone
	Previous_Zone       : string,   -- (decrep) Zone we'll debounce/ignore transition after touch

	Brightness			: number,   -- Lighting brightness
	Ambient				: Color3,   -- Lighting ambient
	ColorBottom			: Color3,   -- Lighting shift bottom
	ColorTop			: Color3,   -- Lighting shift top
	OutdoorColor		: Color3,   -- Lighting outdoor ambience

	ClockTime			: number,   -- Lighting clocktime
	GeographicLatitude	: number,   -- Lighting geograpical latitude

	AtmosphereColor		: Color3,   -- Atmosphere color
	AtmosphereDecay		: Color3,   -- Atmosphere decay color
	AtmosphereDensity	: number,   -- Atmosphere density
	AtmosphereOffset	: number,   -- Atmosphere offset
	AtmosphereGlare		: number,   -- Atmosphere glare
	AtmosphereHaze		: number,   -- Atmosphere haze

	UseColorCorrection	: boolean,  -- Whether the color correction effect should be used
	CCBrightness		: number?,  -- Color correction brightness
	CCContrast			: number?,  -- Color correction contrast
	CCSaturation		: number?,  -- Color correction saturation
	CCTintColor			: Color3?,  -- Color correction tint color

	UseSunrays			: boolean,  -- Whether the sun rays effect should be used
	SunRaysIntensity	: number?,  -- Sun rays intensity
	SunRaysSpread		: number?,  -- Sun rays spread

	UseBloom			: boolean,  -- Whether the bloom effect should be used
	BloomIntensity		: number?,  -- Bloom intensity
	BloomSize			: number?,  -- Bloom size
	BloomThreshold		: number?,  -- Bloom threshold
	
	CloudCover			: number?,  -- Cloud cover amount
	CloudDensity		: number?,  -- Cloud density amount
	CloudColor			: Color3?,  -- Cloud color value
	
	GrassColor			: Color3?,  -- Terrain grass color
	GroundColor			: Color3?,  -- Terrain ground color
	WaterColor			: Color3?,  -- Terrain water color
	WaterWaveSize		: number?,  -- Terrain wave size

	TransitionTime		: number?,  -- How long it should take to transition

	MusicName			: string?,  -- The sound instance name to play
	Volume				: number?,  -- The volume to play the music
	UseAdaptiveMusic	: boolean?, -- Whether the OST is an AdaptiveMusic class

	SkyboxName			: string?,  -- The name of the skybox use

	DiffuseScale		: number?,  -- Lighting diffuse scale
	SpecularScale		: number?,  -- Lighting specular scale
	
	AmbientReverb		: string?,  -- Enum.ReverbType name
	AmbientSound		: string?,  -- Ambient sound name that will play globally (if available)
	
	SongTitle			: string?,  -- The OST song's display name
	SongAuthor			: string?,  -- The OST author's display name
	
	FirstPerson			: boolean?  -- Whether LockFirstPerson is enabled
}

LightingDataTypes.HandleSourceEnum = table.freeze({
	Data = "Data",
	Part = "Part"
})

-- Where a handle's data originally came from: a saved table or a zone part's attributes
export type HandleSource = "Data" | "Part"

-- Public interface of a LightingHandle (see LightingHandler/LightingHandle.luau).
-- Only the usable methods and its source are exposed; the backing data stays internal.
export type Handle = {
	Source: HandleSource,
	SourcePart: BasePart?,

	Get: (self: Handle, fieldName: string) -> StorageTypes.ValidValues?,
	GetAll: (self: Handle) -> ZoneData,
	GetSourcePart: (self: Handle) -> BasePart?,
	Update: (self: Handle, data: StorageTypes.FieldList) -> (),
	FieldExists: (self: Handle, fieldName: string) -> boolean,
	UpdateField: (self: Handle, fieldName: string, value: StorageTypes.ValidValues) -> (),
}

return LightingDataTypes