-- INFINITY: Ladebildschirm + Menü (nur Design, verändert nichts am Spiel)
-- Als LocalScript in StarterPlayer > StarterPlayerScripts einfügen und Play drücken.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

---------------------------------------------------------------- Einstellungen
local TITLE = "INFINITY"
local LOAD_TIME = 6.5 -- Sekunden von 0 bis 100 %
local STATUS_STEPS = {
	{ at = 0.00, text = "INITIALIZING CORE" },
	{ at = 0.18, text = "LOADING MODULES" },
	{ at = 0.40, text = "BUILDING INTERFACE" },
	{ at = 0.62, text = "SYNCING ASSETS" },
	{ at = 0.84, text = "CALIBRATING LOOP" },
	{ at = 1.00, text = "READY" },
}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local SHADE = Color3.fromRGB(200, 200, 200)

local TITLE_FONT = Font.fromEnum(Enum.Font.Michroma)
local MONO_FONT = Font.fromEnum(Enum.Font.RobotoMono)
local MONO_BOLD = Font.new(MONO_FONT.Family, Enum.FontWeight.Bold)

-- Layout in Design-Pixeln (Basis 1920 x 1080, Mitte = 0, 0)
local SYMBOL_Y = -95
local TITLE_Y = 245
local TITLE_SIZE = 92
local TRACKING = 24

-- Menü
local MENU_TITLE = "INFINITY"
local MENU_TABS = { "Main", "Visuals", "Avatar", "Configs", "Settings", "Credits" }
local MENU_SIZE = Vector2.new(760, 480) -- Startgröße in Design-Pixeln
local MENU_MIN = Vector2.new(560, 360)
local MENU_MAX = Vector2.new(1400, 900)

local okRM, rm = pcall(function()
	return GuiService.ReducedMotionEnabled
end)
local REDUCED = okRM and rm == true -- Roblox-Einstellung "Bewegung reduzieren"

---------------------------------------------------------------- Motion (alle Tweens laufen hier durch)
local TOKENS = {
	fast = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	enter = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	pop = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	reveal = TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	exit = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	shock = TweenInfo.new(0.7, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	split = TweenInfo.new(0.75, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut),
	outro = TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
	swap = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	sweep = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
}
local MOTION_PROPS = { Position = true, Size = true, Rotation = true, Scale = true }

-- Bei "Bewegung reduzieren" springen Bewegungen sofort ans Ziel, nur Fades bleiben.
local function tween(inst, token, goals)
	local info = TOKENS[token]
	if REDUCED then
		local fades = {}
		for prop, value in goals do
			if MOTION_PROPS[prop] then
				inst[prop] = value
			else
				fades[prop] = value
			end
		end
		if next(fades) == nil then
			return nil
		end
		goals = fades
		info = TweenInfo.new(math.min(info.Time, 0.15), Enum.EasingStyle.Linear)
	end
	local t = TweenService:Create(inst, info, goals)
	t:Play()
	return t
end

local function waitTween(t)
	if t and t.PlaybackState ~= Enum.PlaybackState.Completed then
		t.Completed:Wait()
	end
end

-- Weicher Übergang eines Werts Richtung Ziel (bildratenunabhängig)
local function approach(current, target, speed, dt)
	return current + (target - current) * (1 - math.exp(-speed * dt))
end

---------------------------------------------------------------- Bausteine
local function new(class, props, parent)
	local inst = Instance.new(class)
	for k, v in props do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function frame(props, parent)
	props.BorderSizePixel = 0
	if props.BackgroundColor3 == nil then
		props.BackgroundColor3 = WHITE
	end
	return new("Frame", props, parent)
end

local function label(props, parent)
	props.BackgroundTransparency = 1
	if props.TextColor3 == nil then
		props.TextColor3 = WHITE
	end
	return new("TextLabel", props, parent)
end

local function round(inst)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, inst)
end

local function nseq(points)
	local kps = {}
	for i, p in points do
		kps[i] = NumberSequenceKeypoint.new(p[1], p[2])
	end
	return NumberSequence.new(kps)
end

local CENTER = Vector2.new(0.5, 0.5)

-- Elemente, die beim Intro auf ihre Ziel-Transparenz eingeblendet werden
local fadeGroups = {}
local function fadeIn(group, inst, prop, target)
	fadeGroups[group] = fadeGroups[group] or {}
	table.insert(fadeGroups[group], { inst = inst, prop = prop, target = target })
	inst[prop] = 1
end

local function showGroup(group, token)
	for _, item in fadeGroups[group] or {} do
		tween(item.inst, token, { [item.prop] = item.target })
	end
end

local function hideGroup(group, token)
	for _, item in fadeGroups[group] or {} do
		tween(item.inst, token, { [item.prop] = 1 })
	end
end

---------------------------------------------------------------- Shared state, cleanup and display features
local Lighting = game:GetService("Lighting")
local Stats = game:GetService("Stats")
local TeleportService = game:GetService("TeleportService")
local ContextActionService = game:GetService("ContextActionService")
local StarterGui = game:GetService("StarterGui")
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local Janitor = { connections = {}, tasks = {}, guis = {}, dead = false }

local function track(connection)
	table.insert(Janitor.connections, connection)
	return connection
end

local function connectTracked(signal, callback)
	return track(signal:Connect(callback))
end

local function onUnload(callback)
	table.insert(Janitor.tasks, callback)
end

local Settings = {
	smoothScrolling = false,
	customFov = false,
	fov = 90,
	cameraSens = false,
	sensMult = 1,
	stretchRes = false,
	stretchV = 0.65,
	stretchH = 1,
	unlockFps = false,
	lowGraphics = false,
	menuKey = Enum.KeyCode.RightShift,
	panicKey = Enum.KeyCode.P,
	uiScale = 1,
	uiTransparency = 0,
	perfStats = false,
	activeFeatures = false,
	customSkin = false,
	rainbowSkin = false,
	rainbowSpeed = 0.25,
	skinColor = Color3.fromRGB(255, 255, 255),
	headless = false,
	korblox = false,
	espPlayers = false, espBoxes = true, espSkeleton = false, espNames = true, espHealth = true, espDistance = true,
	espTracers = false, espChams = false, espStateColors = true, espMaxDist = 500,
	espBosses = false, bossAlert = false,
	hitNumbers = false,
	fullbright = false, customTime = false, timeOfDay = 14, cloudCover = 0.5,
	noShake = false, noHitFx = false,
	playerList = false, radar = false, radarSize = 180, radarRange = 150,
	selfGlow = false, selfColor = Color3.fromRGB(64, 190, 255),
	hitbox = false, hitboxKey = nil, hitboxTeamCheck = false, hitboxSize = 20, hitboxScaling = false,
	hitboxSmart = false, hitboxVisuals = false, hitboxColor = Color3.fromRGB(255, 71, 71), hitboxAlpha = 0.7,
}

-- Entries of the "Active Features" overlay, in display order
local FEATURE_NAMES = {
	{ "hitbox", "Hitbox" },
}

local Hud -- built in buildHud(); Settings changes call Hud.refresh()
local Display = {}
local originals = {}

-- Camera: FOV and stretched resolution. Only while the game uses the Custom camera,
-- so cutscenes, struggle camera and ranked cinematics (Scriptable) stay untouched.
local DISPLAY_STEP = "InfinityDisplay"
local displayBound = false

local function displayStep()
	local cam = workspace.CurrentCamera
	if not cam or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	if Settings.customFov then
		cam.FieldOfView = Settings.fov
	end
	if Settings.stretchRes then
		cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, Settings.stretchH, 0, 0, 0, Settings.stretchV, 0, 0, 0, 1)
	end
end

function Display.refreshBinding()
	local needed = Settings.customFov or Settings.stretchRes
	if needed and not displayBound then
		displayBound = true
		RunService:BindToRenderStep(DISPLAY_STEP, Enum.RenderPriority.Camera.Value + 1, displayStep)
	elseif not needed and displayBound then
		displayBound = false
		RunService:UnbindFromRenderStep(DISPLAY_STEP)
	end
end

function Display.setCustomFov(on)
	local cam = workspace.CurrentCamera
	if on then
		if originals.fov == nil then
			originals.fov = if cam then cam.FieldOfView else 70
		end
	elseif originals.fov ~= nil then
		if cam and cam.CameraType == Enum.CameraType.Custom then
			cam.FieldOfView = originals.fov
		end
		originals.fov = nil
	end
	Settings.customFov = on
	Display.refreshBinding()
	return true
end

-- Camera sensitivity: scales mouse look. Route 1 is UserInputService.MouseDeltaSensitivity, route 2 the
-- Roblox MouseSensitivity setting. Only the first route that accepts a write is used.
local sensRoute = nil

local function sensTargets()
	local routes = {}
	table.insert(routes, {
		name = "delta",
		get = function()
			return UserInputService.MouseDeltaSensitivity
		end,
		set = function(v)
			UserInputService.MouseDeltaSensitivity = v
		end,
	})
	table.insert(routes, {
		name = "game",
		get = function()
			return UserSettings():GetService("UserGameSettings").MouseSensitivity
		end,
		set = function(v)
			UserSettings():GetService("UserGameSettings").MouseSensitivity = v
		end,
	})
	return routes
end

function Display.applySensitivity()
	if Settings.cameraSens then
		if sensRoute then
			return (pcall(sensRoute.set, originals.sens * Settings.sensMult))
		end
		for _, route in sensTargets() do
			local readOk, value = pcall(route.get)
			if readOk and typeof(value) == "number" and value > 0 then
				local writeOk = pcall(route.set, value * Settings.sensMult)
				if writeOk then
					sensRoute = route
					originals.sens = value
					return true
				end
			end
		end
		return false
	end
	if sensRoute then
		local route, base = sensRoute, originals.sens
		sensRoute, originals.sens = nil, nil
		pcall(route.set, base)
	end
	return true
end

-- Unlock FPS: uses the executor's frame-rate cap function, falls back to the Roblox FramerateCap setting
local function findFpsCap()
	local env = nil
	pcall(function()
		env = getgenv()
	end)
	local fenv = nil
	pcall(function()
		fenv = getfenv and getfenv(1)
	end)
	for _, name in { "setfpscap", "set_fps_cap", "setfps", "SetFpsCap" } do
		local fn = (env and env[name]) or (fenv and fenv[name])
		if typeof(fn) == "function" then
			return fn
		end
	end
	return nil
end

function Display.fpsSupported()
	if findFpsCap() then
		return true
	end
	local ok = pcall(function()
		local _ = UserSettings():GetService("UserGameSettings").FramerateCap
	end)
	return ok
end

function Display.setUnlockFps(on)
	local capFn = findFpsCap()
	local function apply(value)
		if capFn then
			return (pcall(capFn, value))
		end
		return (pcall(function()
			UserSettings():GetService("UserGameSettings").FramerateCap = value
		end))
	end
	if on then
		if originals.fpsCap == nil then
			local cap = 60
			pcall(function()
				local value = UserSettings():GetService("UserGameSettings").FramerateCap
				if typeof(value) == "number" and value > 0 then
					cap = value
				end
			end)
			originals.fpsCap = cap
		end
		if apply(999) then
			return true
		end
		originals.fpsCap = nil
		return false
	end
	if originals.fpsCap == nil then
		return true
	end
	local cap = originals.fpsCap
	originals.fpsCap = nil
	apply(cap)
	return true
end

-- Low graphics ("potato"): lowest quality level, no shadows, lights, post effects, atmosphere, particles,
-- no decals / textures, flat plastic materials and low mesh detail. Every changed value is remembered and
-- written back on disable. Objects that appear while it is on are handled too.
local LOW_EMITTERS = { ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true, Sparkles = true }
local LOW_LIGHTS = { PointLight = true, SpotLight = true, SurfaceLight = true }
local pendingRestore = nil -- { list = {...}, index = n } while a restore is still running

local function finishRestore()
	local job = pendingRestore
	if not job then
		return
	end
	pendingRestore = nil
	for i = job.index, 1, -1 do
		local item = job.list[i]
		pcall(function()
			item[1][item[2]] = item[3]
		end)
	end
end

function Display.setLowGraphics(on)
	if on then
		if originals.low then
			return true
		end
		finishRestore() -- never start while an older restore is half done
		local saved = { props = {}, seen = {}, conn = nil }
		originals.low = saved
		local function remember(inst, prop, value)
			local key = saved.seen[inst]
			if not key then
				key = {}
				saved.seen[inst] = key
			end
			if key[prop] then
				return -- first value stays the one that gets restored
			end
			key[prop] = true
			table.insert(saved.props, { inst, prop, inst[prop] })
			inst[prop] = value
		end
		local function lower(inst)
			pcall(function()
				local class = inst.ClassName
				if inst:IsA("PostEffect") or LOW_EMITTERS[class] or LOW_LIGHTS[class] then
					remember(inst, "Enabled", false)
				elseif inst:IsA("Atmosphere") then
					remember(inst, "Density", 0)
					remember(inst, "Haze", 0)
				elseif inst:IsA("MeshPart") then
					remember(inst, "Material", Enum.Material.Plastic)
					remember(inst, "CastShadow", false)
					remember(inst, "RenderFidelity", Enum.RenderFidelity.Performance)
					remember(inst, "TextureID", "")
				elseif inst:IsA("BasePart") and not inst:IsA("Terrain") then
					remember(inst, "Material", Enum.Material.Plastic)
					remember(inst, "CastShadow", false)
				elseif inst:IsA("Decal") or inst:IsA("Texture") then
					remember(inst, "Transparency", 1)
				elseif inst:IsA("Clothing") then
					remember(inst, "Color3", Color3.fromRGB(110, 110, 110))
				end
			end)
		end
		pcall(function()
			saved.quality = settings().Rendering.QualityLevel
			settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		end)
		pcall(function()
			remember(Lighting, "GlobalShadows", false)
			remember(Lighting, "EnvironmentDiffuseScale", 0)
			remember(Lighting, "EnvironmentSpecularScale", 0)
			remember(Lighting, "ShadowSoftness", 0)
		end)
		pcall(function()
			remember(workspace.Terrain, "Decoration", false)
			remember(workspace.Terrain, "WaterReflectance", 0)
			remember(workspace.Terrain, "WaterWaveSize", 0)
		end)
		for _, inst in Lighting:GetDescendants() do
			lower(inst)
		end
		saved.conn = workspace.DescendantAdded:Connect(lower)
		task.spawn(function()
			local count = 0
			for _, inst in workspace:GetDescendants() do
				if originals.low ~= saved then
					return
				end
				lower(inst)
				count += 1
				if count % 300 == 0 then
					task.wait()
				end
			end
		end)
		return true
	end
	local saved = originals.low
	if not saved then
		return true
	end
	originals.low = nil -- stops a scan that is still running
	if saved.conn then
		saved.conn:Disconnect()
	end
	pcall(function()
		if saved.quality ~= nil then
			settings().Rendering.QualityLevel = saved.quality
		end
	end)
	pendingRestore = { list = saved.props, index = #saved.props }
	task.spawn(function()
		local job = pendingRestore
		while job and pendingRestore == job and job.index > 0 do
			local stop = math.max(1, job.index - 1500)
			for i = job.index, stop, -1 do
				local item = job.list[i]
				pcall(function()
					item[1][item[2]] = item[3]
				end)
			end
			job.index = stop - 1
			task.wait()
		end
		if pendingRestore == job then
			pendingRestore = nil
		end
	end)
	return true
end

function Display.restoreAll()
	Display.setLowGraphics(false)
	finishRestore()
	Display.setCustomFov(false)
	Settings.stretchRes = false
	Display.refreshBinding()
	Settings.cameraSens = false
	Display.applySensitivity()
	Display.setUnlockFps(false)
end
onUnload(Display.restoreAll)

---------------------------------------------------------------- Avatar (client-side only: nothing here replicates to the server)
local Avatar = {
	skinOriginal = {},
	bodyColorsOriginal = nil,
	headOriginal = {},
	clothingOriginal = {},
	clothingCreated = {},
	original = nil, -- HumanoidDescription before the first outfit change
	origLeg = nil, -- right-leg asset before Korblox
	busy = false,
	skinPainted = false,
}

-- Config: Korblox right leg (R15) as mesh ids per part. Taken from community scripts, NOT verified on this build.
local KORBLOX_MESHES = { RightUpperLeg = 902942093 }
local KORBLOX_HIDDEN = { "RightLowerLeg", "RightFoot" } -- the Korblox leg covers the whole leg, so these two are hidden
local KORBLOX_TEXTURE = 902843398

local SKIN_PARTS = {
	["Head"] = true, ["Torso"] = true, ["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true,
	["UpperTorso"] = true, ["LowerTorso"] = true,
	["LeftUpperArm"] = true, ["LeftLowerArm"] = true, ["LeftHand"] = true,
	["RightUpperArm"] = true, ["RightLowerArm"] = true, ["RightHand"] = true,
	["LeftUpperLeg"] = true, ["LeftLowerLeg"] = true, ["LeftFoot"] = true,
	["RightUpperLeg"] = true, ["RightLowerLeg"] = true, ["RightFoot"] = true,
}
local BODY_COLOR_PROPS = { "HeadColor3", "TorsoColor3", "LeftArmColor3", "RightArmColor3", "LeftLegColor3", "RightLegColor3" }

local function getCharacter()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character, humanoid
end

function Avatar.paintSkin(color)
	local character = getCharacter()
	if not character then
		return
	end
	Avatar.skinPainted = true
	local colors = character:FindFirstChildOfClass("BodyColors")
	if colors then
		if not Avatar.bodyColorsOriginal then
			Avatar.bodyColorsOriginal = { instance = colors }
			for _, prop in BODY_COLOR_PROPS do
				Avatar.bodyColorsOriginal[prop] = colors[prop]
			end
		end
		for _, prop in BODY_COLOR_PROPS do
			colors[prop] = color
		end
	end
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and SKIN_PARTS[part.Name] then
			if Avatar.skinOriginal[part] == nil then
				Avatar.skinOriginal[part] = part.Color
			end
			part.Color = color
		end
	end
end

function Avatar.restoreSkin()
	local saved = Avatar.bodyColorsOriginal
	if saved then
		Avatar.bodyColorsOriginal = nil
		pcall(function()
			for _, prop in BODY_COLOR_PROPS do
				saved.instance[prop] = saved[prop]
			end
		end)
	end
	for part, color in Avatar.skinOriginal do
		pcall(function()
			part.Color = color
		end)
	end
	table.clear(Avatar.skinOriginal)
	-- The colors the game itself applied are the truth: they live in the character's HumanoidDescription,
	-- which our client-side painting never touches. This also fixes originals that were read too early.
	local wasPainted = Avatar.skinPainted
	Avatar.skinPainted = false
	if wasPainted and not Avatar.look then -- with a copied outfit active the saved colors above are the right ones
		pcall(function()
			local character, humanoid = getCharacter()
			local description = humanoid and humanoid:FindFirstChildOfClass("HumanoidDescription")
			if not character or not description then
				return
			end
			local byPart = {
				Head = description.HeadColor,
				Torso = description.TorsoColor, UpperTorso = description.TorsoColor, LowerTorso = description.TorsoColor,
				["Left Arm"] = description.LeftArmColor, LeftUpperArm = description.LeftArmColor,
				LeftLowerArm = description.LeftArmColor, LeftHand = description.LeftArmColor,
				["Right Arm"] = description.RightArmColor, RightUpperArm = description.RightArmColor,
				RightLowerArm = description.RightArmColor, RightHand = description.RightArmColor,
				["Left Leg"] = description.LeftLegColor, LeftUpperLeg = description.LeftLegColor,
				LeftLowerLeg = description.LeftLegColor, LeftFoot = description.LeftLegColor,
				["Right Leg"] = description.RightLegColor, RightUpperLeg = description.RightLegColor,
				RightLowerLeg = description.RightLegColor, RightFoot = description.RightLegColor,
			}
			local colors = character:FindFirstChildOfClass("BodyColors")
			if colors then
				colors.HeadColor3 = description.HeadColor
				colors.TorsoColor3 = description.TorsoColor
				colors.LeftArmColor3 = description.LeftArmColor
				colors.RightArmColor3 = description.RightArmColor
				colors.LeftLegColor3 = description.LeftLegColor
				colors.RightLegColor3 = description.RightLegColor
			end
			for name, color in byPart do
				local part = character:FindFirstChild(name)
				if part and part:IsA("BasePart") then
					part.Color = color
				end
			end
		end)
	end
end

function Avatar.refreshSkin()
	if Settings.customSkin then
		if not Settings.rainbowSkin then
			Avatar.paintSkin(Settings.skinColor)
		end
	else
		Avatar.restoreSkin()
	end
end

function Avatar.setHeadless(on)
	local character = getCharacter()
	local head = character and character:FindFirstChild("Head")
	if on and head and head:IsA("BasePart") then
		local function hide(inst)
			if Avatar.headOriginal[inst] == nil then
				Avatar.headOriginal[inst] = inst.Transparency
			end
			inst.Transparency = 1
		end
		hide(head)
		for _, child in head:GetChildren() do
			if child:IsA("Decal") then
				hide(child)
			end
		end
		return
	end
	for inst, value in Avatar.headOriginal do
		pcall(function()
			inst.Transparency = value
		end)
	end
	table.clear(Avatar.headOriginal)
end

-- Korblox: the three right-leg MeshParts get the Korblox mesh and texture. Direct write, nothing replicates.
Avatar.korbloxOriginal = {}
Avatar.korbloxHidden = {}

function Avatar.restoreKorblox()
	for part, value in Avatar.korbloxHidden do
		pcall(function()
			part.Transparency = value
		end)
	end
	table.clear(Avatar.korbloxHidden)
	for part, saved in Avatar.korbloxOriginal do
		pcall(function()
			part.MeshId = saved.mesh
			part.TextureID = saved.texture
			for _, appearance in saved.appearances do
				appearance.Parent = part
			end
		end)
	end
	table.clear(Avatar.korbloxOriginal)
end

function Avatar.applyKorblox()
	local character = getCharacter()
	if not character then
		return false, "NO CHARACTER"
	end
	local parts = {}
	for name, id in KORBLOX_MESHES do
		local part = character:FindFirstChild(name)
		if not part or not part:IsA("MeshPart") then
			return false, "NO LEG PARTS"
		end
		parts[part] = id
	end
	Avatar.restoreKorblox()
	for _, name in KORBLOX_HIDDEN do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			Avatar.korbloxHidden[part] = part.Transparency
			part.Transparency = 1
		end
	end
	for part, id in parts do
		local saved = { mesh = part.MeshId, texture = part.TextureID, appearances = {} }
		Avatar.korbloxOriginal[part] = saved
		local wrote = pcall(function()
			for _, child in part:GetChildren() do
				if child:IsA("SurfaceAppearance") then
					table.insert(saved.appearances, child)
					child.Parent = nil
				end
			end
			part.MeshId = "rbxassetid://" .. id
			part.TextureID = "rbxassetid://" .. KORBLOX_TEXTURE
		end)
		local readback = ""
		pcall(function()
			readback = part.MeshId
		end)
		if not wrote or not string.find(readback, tostring(id), 1, true) then
			Avatar.restoreKorblox()
			return false, "WRITE BLOCKED"
		end
	end
	return true
end

function Avatar.restoreVisual()
	Avatar.restoreSkin()
	Avatar.setHeadless(false)
	Avatar.restoreKorblox()
end

function Avatar.reapplyVisual()
	Avatar.refreshSkin()
	if Settings.headless then
		Avatar.setHeadless(true)
	end
	if Settings.korblox then
		Avatar.applyKorblox()
	end
end

local function snapshotOriginal(humanoid)
	if not Avatar.original then
		local ok, description = pcall(function()
			return humanoid:GetAppliedDescription()
		end)
		if ok and description then
			Avatar.original = description
		end
	end
end

local function applyDescription(humanoid, description)
	return (pcall(function()
		humanoid:ApplyDescriptionAsync(description)
	end))
end

-- Applies a HumanoidDescription to the local character (visual only). Yields, call from a task.
function Avatar.applyOutfit(description)
	local _, humanoid = getCharacter()
	if not humanoid or Avatar.busy then
		return false
	end
	Avatar.busy = true
	snapshotOriginal(humanoid)
	local copy = description:Clone()
	Avatar.restoreVisual()
	local ok = applyDescription(humanoid, copy)
	task.wait(0.2)
	Avatar.reapplyVisual()
	Avatar.busy = false
	return ok
end

function Avatar.copyUserId(userId)
	local lookupOk, description = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(userId)
	end)
	if not lookupOk or not description then
		return false, "LOOKUP FAILED"
	end
	if Avatar.applyOutfit(description) then
		Avatar.copyTarget = { userId = userId }
		return true
	end
	return false, "APPLY FAILED"
end

-- Direct copy of another player's look from the character you can see (client-side only).
-- Everything of yours that gets replaced is stored in Avatar.look and put back by Reset Outfit.
local LOOK_PARTS = {
	"Head", "UpperTorso", "LowerTorso",
	"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}
local CLOTHING_CLASSES = { Shirt = true, Pants = true, ShirtGraphic = true }

Avatar.look = nil
Avatar.copyTarget = nil -- { player = Player?, userId = number }: who the current outfit was copied from
Avatar.applying = false

local function snapshotLook(character, humanoid)
	if Avatar.look then
		return
	end
	local look = { accessories = {}, clothing = {}, parts = {}, copiedAccessories = {}, copiedClothing = {} }
	local colors = character:FindFirstChildOfClass("BodyColors")
	if colors then
		look.bodyColors = { instance = colors }
		for _, prop in BODY_COLOR_PROPS do
			look.bodyColors[prop] = colors[prop]
		end
	end
	for _, child in character:GetChildren() do
		if child:IsA("Accessory") then
			table.insert(look.accessories, child)
		elseif CLOTHING_CLASSES[child.ClassName] then
			table.insert(look.clothing, child)
		end
	end
	local head = character:FindFirstChild("Head")
	local face = head and head:FindFirstChildOfClass("Decal")
	if face then
		look.face = { decal = face, texture = face.Texture }
	end
	for _, name in LOOK_PARTS do
		local part = character:FindFirstChild(name)
		if part and part:IsA("MeshPart") then
			look.parts[part] = { mesh = part.MeshId, texture = part.TextureID, color = part.Color, appearances = {} }
		end
	end
	Avatar.look = look
end

function Avatar.resetLook()
	local look = Avatar.look
	if not look then
		return true
	end
	Avatar.look = nil
	local character, humanoid = getCharacter()
	for _, copied in look.copiedAccessories do
		pcall(function()
			copied:Destroy()
		end)
	end
	for _, copied in look.copiedClothing do
		pcall(function()
			copied:Destroy()
		end)
	end
	for _, accessory in look.accessories do
		pcall(function()
			if humanoid then
				humanoid:AddAccessory(accessory)
			else
				accessory.Parent = character
			end
		end)
	end
	for _, item in look.clothing do
		pcall(function()
			item.Parent = character
		end)
	end
	if look.bodyColors then
		pcall(function()
			for _, prop in BODY_COLOR_PROPS do
				look.bodyColors.instance[prop] = look.bodyColors[prop]
			end
		end)
	end
	if look.face then
		pcall(function()
			look.face.decal.Texture = look.face.texture
		end)
	end
	for part, saved in look.parts do
		pcall(function()
			part.MeshId = saved.mesh
			part.TextureID = saved.texture
			part.Color = saved.color
			for _, child in part:GetChildren() do
				if child:IsA("SurfaceAppearance") then
					child:Destroy()
				end
			end
			for _, appearance in saved.appearances do
				appearance.Parent = part
			end
		end)
	end
	return true
end

function Avatar.copyCharacter(source)
	local character, humanoid = getCharacter()
	if not character or not humanoid then
		return false, "NO CHARACTER"
	end
	if not source or source == character or not source:FindFirstChildOfClass("Humanoid") then
		return false, "TARGET NOT LOADED"
	end
	Avatar.applying = true
	Avatar.restoreVisual() -- clean parts first: skin / headless / Korblox are laid over again below, and the snapshot must hold real colors
	snapshotLook(character, humanoid)
	local look = Avatar.look

	-- accessories
	for _, child in character:GetChildren() do
		if child:IsA("Accessory") then
			if table.find(look.accessories, child) then
				child.Parent = nil
			else
				child:Destroy()
			end
		end
	end
	for _, child in source:GetChildren() do
		if child:IsA("Accessory") then
			local ok, clone = pcall(function()
				return child:Clone()
			end)
			if ok and clone then
				if pcall(function()
					humanoid:AddAccessory(clone)
				end) then
					table.insert(look.copiedAccessories, clone)
				else
					clone:Destroy()
				end
			end
		end
	end

	-- clothing
	for _, child in character:GetChildren() do
		if CLOTHING_CLASSES[child.ClassName] then
			if table.find(look.clothing, child) then
				child.Parent = nil
			else
				child:Destroy()
			end
		end
	end
	for _, child in source:GetChildren() do
		if CLOTHING_CLASSES[child.ClassName] then
			local ok, clone = pcall(function()
				return child:Clone()
			end)
			if ok and clone then
				clone.Parent = character
				table.insert(look.copiedClothing, clone)
			end
		end
	end

	-- body colors and face
	local mine, theirs = character:FindFirstChildOfClass("BodyColors"), source:FindFirstChildOfClass("BodyColors")
	if mine and theirs then
		pcall(function()
			for _, prop in BODY_COLOR_PROPS do
				mine[prop] = theirs[prop]
			end
		end)
	end
	local myHead, theirHead = character:FindFirstChild("Head"), source:FindFirstChild("Head")
	if myHead and theirHead then
		local myFace, theirFace = myHead:FindFirstChildOfClass("Decal"), theirHead:FindFirstChildOfClass("Decal")
		if myFace and theirFace then
			pcall(function()
				myFace.Texture = theirFace.Texture
			end)
		end
	end

	-- body part meshes, textures and colors (needs the executor to allow writing them)
	for _, name in LOOK_PARTS do
		local myPart, theirPart = character:FindFirstChild(name), source:FindFirstChild(name)
		local saved = myPart and look.parts[myPart]
		if saved and theirPart and theirPart:IsA("MeshPart") then
			pcall(function()
				for _, child in myPart:GetChildren() do
					if child:IsA("SurfaceAppearance") then
						table.insert(saved.appearances, child)
						child.Parent = nil
					end
				end
				myPart.MeshId = theirPart.MeshId
				myPart.TextureID = theirPart.TextureID
				myPart.Color = theirPart.Color
				for _, child in theirPart:GetChildren() do
					if child:IsA("SurfaceAppearance") then
						child:Clone().Parent = myPart
					end
				end
			end)
		end
	end

	Avatar.applying = false
	Avatar.reapplyVisual()
	return true
end

function Avatar.copyPlayer(other)
	if other and other.Character then
		local ok, reason = Avatar.copyCharacter(other.Character)
		if ok then
			Avatar.copyTarget = { player = other, userId = other.UserId }
		end
		return ok, reason
	end
	return Avatar.copyUserId(other.UserId)
end

function Avatar.copyUsername(name)
	local query = string.lower(name)
	for _, other in Players:GetPlayers() do
		if other ~= player and (string.lower(other.Name) == query or string.lower(other.DisplayName) == query) then
			return Avatar.copyPlayer(other)
		end
	end
	local lookupOk, userId = pcall(function()
		return Players:GetUserIdFromNameAsync(name)
	end)
	if not lookupOk or typeof(userId) ~= "number" then
		return false, "USER NOT FOUND"
	end
	return Avatar.copyUserId(userId)
end

function Avatar.resetOutfit()
	Avatar.copyTarget = nil
	Avatar.restoreVisual()
	Avatar.resetLook()
	if Avatar.original then
		Avatar.applyOutfit(Avatar.original)
		Avatar.original = nil
	else
		Avatar.reapplyVisual()
	end
	return true
end

local function parseAssetId(text)
	local digits = string.match(tostring(text or ""), "%d+")
	return digits and tonumber(digits) or nil
end
Avatar.parseAssetId = parseAssetId

local function loadAsset(id)
	local ok, objects = pcall(function()
		return game:GetObjects("rbxassetid://" .. id)
	end)
	if ok and typeof(objects) == "table" then
		return objects
	end
	return nil
end

function Avatar.wearAccessory(id)
	local _, humanoid = getCharacter()
	if not humanoid then
		return false, "NO CHARACTER"
	end
	local objects = loadAsset(id)
	if not objects then
		return false, "LOAD FAILED"
	end
	local accessory = nil
	for _, object in objects do
		if object:IsA("Accessory") then
			accessory = object
		elseif not accessory then
			accessory = object:FindFirstChildWhichIsA("Accessory", true)
		end
	end
	if not accessory then
		for _, object in objects do
			pcall(function()
				object:Destroy()
			end)
		end
		return false, "NOT AN ACCESSORY"
	end
	snapshotOriginal(humanoid)
	return (pcall(function()
		humanoid:AddAccessory(accessory)
	end)), "WEAR FAILED"
end

function Avatar.removeAccessories()
	local _, humanoid = getCharacter()
	if not humanoid then
		return false
	end
	snapshotOriginal(humanoid)
	return (pcall(function()
		humanoid:RemoveAccessories()
	end))
end

-- Clothing: the id can be a catalog item (its template is read from the loaded asset) or a template image
function Avatar.applyClothing(className, property, id)
	local character = getCharacter()
	if not character then
		return false, "NO CHARACTER"
	end
	local template = "rbxassetid://" .. id
	local objects = loadAsset(id)
	if objects then
		for _, object in objects do
			if object:IsA(className) and typeof(object[property]) == "string" and object[property] ~= "" then
				template = object[property]
			end
			pcall(function()
				object:Destroy()
			end)
		end
	end
	local clothing = character:FindFirstChildOfClass(className)
	if not clothing then
		clothing = Instance.new(className)
		clothing.Parent = character
		Avatar.clothingCreated[className] = clothing
	elseif Avatar.clothingOriginal[className] == nil then
		Avatar.clothingOriginal[className] = { clothing, clothing[property] }
	end
	clothing[property] = template
	return true
end

function Avatar.resetClothing()
	for className, item in Avatar.clothingOriginal do
		pcall(function()
			local property = if className == "Shirt" then "ShirtTemplate" else "PantsTemplate"
			item[1][property] = item[2]
		end)
	end
	table.clear(Avatar.clothingOriginal)
	for _, created in Avatar.clothingCreated do
		pcall(function()
			created:Destroy()
		end)
	end
	table.clear(Avatar.clothingCreated)
end

function Avatar.resetAll()
	Avatar.restoreVisual()
	Avatar.resetClothing()
end

-- Rainbow skin and respawn handling
connectTracked(RunService.Heartbeat, function()
	if Settings.customSkin and Settings.rainbowSkin then
		Avatar.paintSkin(Color3.fromHSV((os.clock() * Settings.rainbowSpeed) % 1, 0.9, 1))
	end
end)

-- After a respawn the copied outfit is put back right away: the copy runs as soon as the humanoid exists,
-- a guard removes anything the game adds on its own in the first seconds, and two quick follow-up passes
-- catch parts that arrive late.
connectTracked(player.CharacterAdded, function(character)
	table.clear(Avatar.skinOriginal)
	table.clear(Avatar.headOriginal)
	table.clear(Avatar.clothingOriginal)
	table.clear(Avatar.clothingCreated)
	Avatar.bodyColorsOriginal = nil
	Avatar.original = nil
	Avatar.korbloxOriginal = {}
	Avatar.korbloxHidden = {}
	Avatar.look = nil
	Avatar.applying = false
	Avatar.busy = false
	local humanoid = character:WaitForChild("Humanoid", 10)
	if Janitor.dead or player.Character ~= character or not humanoid then
		return
	end
	local target = Avatar.copyTarget
	local guard = nil
	if target and target.player then
		guard = connectTracked(character.ChildAdded, function(child)
			local look = Avatar.look
			if Avatar.applying or not look then
				return
			end
			if (child:IsA("Accessory") or CLOTHING_CLASSES[child.ClassName])
				and not table.find(look.copiedAccessories, child)
				and not table.find(look.copiedClothing, child)
			then
				child:Destroy()
			end
		end)
		task.delay(3, function()
			guard:Disconnect()
		end)
	end
	local function pass(first)
		if Janitor.dead or player.Character ~= character then
			return
		end
		local current = Avatar.copyTarget
		if current then
			local source = current.player and current.player.Character
			if source and source ~= character then
				Avatar.copyCharacter(source)
			elseif first and current.userId then
				task.spawn(Avatar.copyUserId, current.userId)
			end
		end
		Avatar.reapplyVisual()
	end
	pass(true)
	task.wait(0.4)
	pass(false)
	task.wait(1.1)
	pass(false)
end)

onUnload(function()
	Avatar.copyTarget = nil
	-- switch every avatar feature off first, so nothing gets laid over the restored look again
	Settings.customSkin, Settings.rainbowSkin, Settings.headless, Settings.korblox = false, false, false, false
	Avatar.restoreVisual()
	Avatar.resetClothing()
	Avatar.resetLook()
	if Avatar.original then
		task.spawn(function()
			Avatar.applyOutfit(Avatar.original)
		end)
	end
end)

-- Unload: restores everything, disconnects, unbinds keys and destroys every Infinity GUI.
-- Running the script again unloads the previous copy first.
local sharedEnv = nil
pcall(function()
	sharedEnv = getgenv()
end)

local function unloadAll()
	if Janitor.dead then
		return
	end
	Janitor.dead = true
	for _, callback in Janitor.tasks do
		pcall(callback)
	end
	for _, connection in Janitor.connections do
		pcall(function()
			connection:Disconnect()
		end)
	end
	pcall(function()
		ContextActionService:UnbindAction("InfinityMenuToggle")
	end)
	pcall(function()
		ContextActionService:UnbindAction("InfinityPanic")
	end)
	pcall(function()
		RunService:UnbindFromRenderStep(DISPLAY_STEP)
	end)
	for _, created in Janitor.guis do
		pcall(function()
			created:Destroy()
		end)
	end
	pcall(function()
		for _, child in playerGui:GetChildren() do
			if string.sub(child.Name, 1, 8) == "Infinity" then
				child:Destroy()
			end
		end
	end)
	if sharedEnv and sharedEnv.InfinityUnload == unloadAll then
		sharedEnv.InfinityUnload = nil
	end
	if sharedEnv then
		sharedEnv.InfinityError = nil
	end
end

if sharedEnv then
	if typeof(sharedEnv.InfinityUnload) == "function" then
		pcall(sharedEnv.InfinityUnload)
	end
	sharedEnv.InfinityUnload = unloadAll
end

---------------------------------------------------------------- ScreenGuis
-- DisplayOrder: 900 Menü, 1000 Effekte (Vollbild), 1001 HUD (sicherer Bereich), 1002 Übergang
local function makeGui(name, insets, order)
	local old = playerGui:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local created = new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		DisplayOrder = order,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = insets,
		SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
	}, playerGui)
	table.insert(Janitor.guis, created)
	return created
end

-- Wurzel mit Geräte-Skalierung: Kinder werden in Design-Pixeln gebaut.
local function scaledRoot(gui, z)
	local root = frame({
		Name = "Root",
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = z,
	}, gui)
	return root, new("UIScale", {}, root)
end

---------------------------------------------------------------- Gemeinsame Effekte
local GLYPHS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%&@*+=<>/|"

local function randomGlyph()
	local i = math.random(1, #GLYPHS)
	return GLYPHS:sub(i, i)
end

-- Unendlich-Kurve (Lemniskate), a = halbe Breite
local function lemniscate(t, a)
	local s, c = math.sin(t), math.cos(t)
	local k = 1 / (1 + s * s)
	return a * c * k, a * s * c * k
end

-- Text löst sich aus zufälligen Zeichen auf; ein neuer Aufruf bricht den alten ab
local scrambleIds = {}
local function scramble(lbl, text, duration)
	local id = (scrambleIds[lbl] or 0) + 1
	scrambleIds[lbl] = id
	if REDUCED then
		lbl.Text = text
		return
	end
	task.spawn(function()
		local t0 = os.clock()
		while scrambleIds[lbl] == id do
			local p = math.clamp((os.clock() - t0) / duration, 0, 1)
			local shown = math.floor(p * #text)
			local out = table.create(#text)
			for k = 1, #text do
				local ch = text:sub(k, k)
				out[k] = if k <= shown or ch == " " then ch else randomGlyph()
			end
			lbl.Text = table.concat(out)
			if p >= 1 then
				return
			end
			task.wait(0.03)
		end
	end)
end

---------------------------------------------------------------- HUD overlays (Performance Stats, Active Features)
local HUD_GRAY = Color3.fromRGB(125, 125, 125)

local function buildHud()
	local hudGui = makeGui("InfinityHud", Enum.ScreenInsets.CoreUISafeInsets, 899)
	local hudRoot, hudScale = scaledRoot(hudGui, 1)

	local stack = frame({
		Name = "Stack",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
	}, hudRoot)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, stack)

	local function card(name, order, title)
		local c = frame({
			Name = name,
			BackgroundColor3 = Color3.fromRGB(11, 11, 11),
			BackgroundTransparency = 0.12,
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			Visible = false,
			LayoutOrder = order,
		}, stack)
		new("UICorner", { CornerRadius = UDim.new(0, 8) }, c)
		new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, c)
		new("UIPadding", {
			PaddingTop = UDim.new(0, 9),
			PaddingBottom = UDim.new(0, 9),
			PaddingLeft = UDim.new(0, 13),
			PaddingRight = UDim.new(0, 13),
		}, c)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5) }, c)
		label({
			Name = "Title",
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			FontFace = MONO_FONT,
			TextSize = 12,
			Text = title,
			TextColor3 = HUD_GRAY,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 0,
		}, c)
		local text = label({
			Name = "Text",
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			FontFace = MONO_FONT,
			TextSize = 14,
			Text = "",
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 1,
		}, c)
		return c, text
	end

	local statsCard, statsText = card("Stats", 1, "PERFORMANCE")
	local activeCard, activeText = card("Active", 2, "ACTIVE FEATURES")
	statsText.Text = "FPS   --\nPING  --\nMEM   --"

	local fpsTime, fpsFrames = 0, 0
	connectTracked(RunService.RenderStepped, function(dt)
		if not Settings.perfStats then
			fpsTime, fpsFrames = 0, 0
			return
		end
		fpsTime += dt
		fpsFrames += 1
		if fpsTime < 0.25 then
			return
		end
		local fps = fpsFrames / fpsTime
		fpsTime, fpsFrames = 0, 0
		local ping, memory = nil, nil
		pcall(function()
			ping = Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		pcall(function()
			memory = Stats:GetTotalMemoryUsageMb()
		end)
		statsText.Text = string.format(
			"FPS   %d\nPING  %s\nMEM   %s",
			math.floor(fps + 0.5),
			if ping then string.format("%d ms", math.floor(ping + 0.5)) else "n/a",
			if memory then string.format("%d MB", math.floor(memory + 0.5)) else "n/a"
		)
	end)

	local api = {}
	function api.refresh()
		statsCard.Visible = Settings.perfStats
		local lines = {}
		for _, item in FEATURE_NAMES do
			if Settings[item[1]] then
				table.insert(lines, item[2])
			end
		end
		activeText.Text = if #lines > 0 then table.concat(lines, "\n") else "None"
		activeText.TextColor3 = if #lines > 0 then WHITE else HUD_GRAY
		activeCard.Visible = Settings.activeFeatures
	end
	function api.relayout()
		local view = camera.ViewportSize
		if view.X < 1 or view.Y < 1 then
			view = Vector2.new(1920, 1080)
		end
		local s = math.clamp(math.min(view.X / 1920, view.Y / 1080), if TOUCH_ONLY then 1.1 else 0.8, 1.5)
		s = math.clamp(s * Settings.uiScale, 0.6, 2.2)
		hudRoot.Size = UDim2.fromScale(1 / s, 1 / s)
		hudScale.Scale = s
	end
	connectTracked(camera:GetPropertyChangedSignal("ViewportSize"), api.relayout)
	api.relayout()
	api.refresh()
	Hud = api
end

-- Top-right notification stack (shown when a feature is toggled)
local notifyStack
local notifyOrder = 0
local function buildNotifier()
	local gui = makeGui("InfinityNotify", Enum.ScreenInsets.CoreUISafeInsets, 1003)
	local root = frame({ Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, gui)
	local scale = new("UIScale", {}, root)
	notifyStack = frame({
		Name = "Stack",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(280, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, root)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right }, notifyStack)
	local function rescale()
		local view = camera.ViewportSize
		if view.X < 1 or view.Y < 1 then
			view = Vector2.new(1920, 1080)
		end
		local s = math.clamp(math.min(view.X / 1920, view.Y / 1080), 0.8, 1.5)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	connectTracked(camera:GetPropertyChangedSignal("ViewportSize"), rescale)
	rescale()
end

local function Notify(name, on)
	if not notifyStack then
		return
	end
	notifyOrder += 1
	local accent = if on then Color3.fromRGB(90, 230, 120) else Color3.fromRGB(255, 71, 71)
	local card = frame({
		BackgroundColor3 = Color3.fromRGB(11, 11, 11),
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = notifyOrder,
	}, notifyStack)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, card)
	new("UIStroke", { Color = accent, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, card)
	label({
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = MONO_FONT,
		TextSize = 13,
		Text = string.upper(name) .. "   " .. (if on then "ON" else "OFF"),
		TextColor3 = accent,
	}, card)
	tween(card, "fast", { BackgroundTransparency = 0.1 })
	task.delay(2.2, function()
		if card.Parent then
			tween(card, "exit", { BackgroundTransparency = 1 })
			task.wait(0.35)
			card:Destroy()
		end
	end)
end

---------------------------------------------------------------- Visuals engine (screen overlay + lighting, nothing replicates)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Config: names taken from the game dump (Combat.lua, Hitboxes.lua, BossController.lua, EffectsController.lua)
local BOSS_FOLDER = "_BOSSES"
local ESP_STEP = "InfinityEsp"
local UI_FONT_MENU = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
local BOSS_NEAR_DISTANCE, BOSS_FAR_DISTANCE = 150, 260
local LOW_HEALTH = 0.35
local COLOR_NORMAL = Color3.fromRGB(255, 255, 255)
local COLOR_PVP = Color3.fromRGB(255, 64, 64)
local COLOR_LOW = Color3.fromRGB(255, 146, 51)
local COLOR_KNOCKED = Color3.fromRGB(130, 130, 130)
local COLOR_BOSS = Color3.fromRGB(200, 90, 255)
local COLOR_GOOD = Color3.fromRGB(90, 230, 120)

local BONES_R15 = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local BONES_R6 = {
	{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" }, { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}
local HIT_MAX_FLOATS, HIT_LIFETIME = 60, 1.3
local HIT_REACH, HIT_ATTACK_GRACE = 22, 0.8 -- reach is 7 bare / 15 with a weapon (Combat.lua) plus slack for movement and latency
local HIT_FONT = Font.fromEnum(Enum.Font.GothamBold)

-- One notification per failing part, so a bug in one visual neither floods the console nor takes the menu down
local reportedErrors = {}
local function reportError(tag, err)
	if reportedErrors[tag] then
		return
	end
	reportedErrors[tag] = true
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "Infinity",
			Text = tag .. ": " .. string.sub(tostring(err), 1, 140),
			Duration = 12,
		})
	end)
end

-- Hitbox state lives here so the ESP can ask for the real (unexpanded) body size; the logic is further below
local Hitbox = { entries = {}, count = 0, capturing = false, statusLabel = nil, lastStatus = "" }

local Visuals = {
	entries = {},
	healthSeen = {},
	floats = {},
	bossSeen = {},
	bossNear = {},
	scanned = false,
	saved = {},
	postDisabled = {},
	lastList = 0,
	frames = 0,
	lastStep = 0,
	lastAttack = 0,
}

-- Knocked / PVP are read as BoolValue child or attribute (the dump shows both a BoolValue and attribute-style state)
local function stateFlag(character, name)
	local value = character:FindFirstChild(name)
	if value and value:IsA("BoolValue") then
		return value.Value
	end
	return character:GetAttribute(name) == true
end

local function newLine(parent)
	return new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BorderSizePixel = 0,
		BackgroundColor3 = WHITE,
		Visible = false,
	}, parent)
end

local function setLine(line, a, b, thickness)
	local delta = b - a
	local length = delta.Magnitude
	if length < 0.5 then
		line.Visible = false
		return
	end
	line.Size = UDim2.fromOffset(length, thickness)
	line.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
	line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	line.Visible = true
end

local function project(cam, position)
	local point = cam:WorldToViewportPoint(position)
	if point.Z <= 0 then
		return nil
	end
	return Vector2.new(point.X, point.Y), point.Z
end

local function textLabel(parent, size)
	return new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(200, 14),
		FontFace = MONO_FONT,
		TextSize = size or 12,
		TextColor3 = WHITE,
		TextStrokeTransparency = 0.45,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		Text = "",
		Visible = false,
	}, parent)
end

local function collectTargets()
	local list = {}
	if Settings.espPlayers or Settings.radar or Settings.playerList then
		for _, other in Players:GetPlayers() do
			local character = other ~= player and other.Character
			if character then
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				local root = character:FindFirstChild("HumanoidRootPart")
				if humanoid and root and root:IsA("BasePart") and humanoid.Health > 0 then
					table.insert(list, { model = character, humanoid = humanoid, root = root, name = other.DisplayName, boss = false })
				end
			end
		end
	end
	local folder = workspace:FindFirstChild(BOSS_FOLDER)
	if folder then
		for _, model in folder:GetChildren() do
			if model:IsA("Model") then
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
				if humanoid and root and humanoid.Health > 0 then
					table.insert(list, { model = model, humanoid = humanoid, root = root, name = model.Name, boss = true })
				end
			end
		end
	end
	return list
end

---------------------------------------------------------------- Build
function Visuals.build()
	local gui = makeGui("InfinityEsp", Enum.ScreenInsets.None, 897)
	gui.IgnoreGuiInset = true
	Visuals.gui = gui
	local layer = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, gui)
	Visuals.layer = layer
	local hudLayer = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, gui)

	-- radar
	local radar = new("Frame", {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -20), Size = UDim2.fromOffset(180, 180),
		BackgroundColor3 = Color3.fromRGB(11, 11, 11), BackgroundTransparency = 0.25, BorderSizePixel = 0, Visible = false,
		ClipsDescendants = true,
	}, hudLayer)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, radar)
	new("UIStroke", { Color = WHITE, Transparency = 0.8, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, radar)
	local ringMid = new("Frame", {
		AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1, BorderSizePixel = 0,
	}, radar)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ringMid)
	new("UIStroke", { Color = WHITE, Transparency = 0.9 }, ringMid)
	local selfDot = new("Frame", {
		AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(8, 8),
		BackgroundColor3 = WHITE, BorderSizePixel = 0,
	}, radar)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, selfDot)
	Visuals.radar, Visuals.radarDots = radar, {}

	-- player list
	local list = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(190, 0),
		AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Color3.fromRGB(11, 11, 11),
		BackgroundTransparency = 0.15, BorderSizePixel = 0, Visible = false,
	}, hudLayer)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, list)
	new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, list)
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, list)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, list)
	Visuals.list, Visuals.listRows = list, {}
	for i = 1, 10 do
		local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = i, Visible = false }, list)
		local rowName = new("TextLabel", {
			BackgroundTransparency = 1, Size = UDim2.new(1, -52, 0, 14), FontFace = UI_FONT_MENU, TextSize = 13,
			TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "",
		}, row)
		local rowDist = new("TextLabel", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(50, 14),
			FontFace = MONO_FONT, TextSize = 11, TextColor3 = Color3.fromRGB(125, 125, 125), TextXAlignment = Enum.TextXAlignment.Right, Text = "",
		}, row)
		local barBack = new("Frame", {
			Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = Color3.fromRGB(38, 38, 38), BorderSizePixel = 0,
		}, row)
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, barBack)
		local barFill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = COLOR_GOOD, BorderSizePixel = 0 }, barBack)
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, barFill)
		Visuals.listRows[i] = { row = row, name = rowName, dist = rowDist, fill = barFill }
	end

	-- toast (boss alert)
	local toast = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 24), Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Color3.fromRGB(11, 11, 11), BackgroundTransparency = 0.1,
		BorderSizePixel = 0, Visible = false,
	}, hudLayer)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, toast)
	new("UIStroke", { Color = COLOR_BOSS, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, toast)
	new("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }, toast)
	Visuals.toastText = new("TextLabel", {
		BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 36), AutomaticSize = Enum.AutomaticSize.X,
		FontFace = MONO_FONT, TextSize = 15, TextColor3 = WHITE, Text = "",
	}, toast)
	Visuals.toast = toast
	Visuals.toastToken = 0

	Visuals.bind()
	-- fallback: if the render step ever stalls, Heartbeat keeps the visuals alive
	connectTracked(RunService.Heartbeat, function()
		if not Janitor.dead and os.clock() - Visuals.lastStep > 0.25 then
			Visuals.step()
		end
	end)
	connectTracked(player.CharacterAdded, function(character)
		task.spawn(function()
			character:WaitForChild("HumanoidRootPart", 10)
			if not Janitor.dead and player.Character == character then
				Visuals.refreshSelf()
			end
		end)
	end)
	connectTracked(Lighting.DescendantAdded, function(inst)
		if Settings.noHitFx and inst:IsA("PostEffect") then
			if #Visuals.postDisabled > 40 then
				for index = #Visuals.postDisabled, 1, -1 do
					if not Visuals.postDisabled[index][1].Parent then
						table.remove(Visuals.postDisabled, index)
					end
				end
			end
			table.insert(Visuals.postDisabled, { inst, inst.Enabled })
			inst.Enabled = false
		end
	end)
end

function Visuals.bind()
	pcall(function()
		RunService:UnbindFromRenderStep(ESP_STEP)
	end)
	local bound, err = pcall(function()
		RunService:BindToRenderStep(ESP_STEP, Enum.RenderPriority.Camera.Value + 2, Visuals.step)
	end)
	if not bound then
		reportError("Visuals bind", err)
	end
end

function Visuals.showToast(text)
	local toast = Visuals.toast
	if not toast then
		return
	end
	Visuals.toastToken += 1
	local mine = Visuals.toastToken
	Visuals.toastText.Text = text
	toast.Visible = true
	task.delay(3.5, function()
		if Visuals.toastToken == mine and toast.Parent then
			toast.Visible = false
		end
	end)
end

---------------------------------------------------------------- ESP entries
local function createEntry()
	local layer = Visuals.layer
	local e = {}
	e.box = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false }, layer)
	e.boxStroke = new("UIStroke", { Thickness = 1.5, Color = WHITE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, e.box)
	e.name = textLabel(layer, 12)
	e.dist = textLabel(layer, 11)
	e.dist.AnchorPoint = Vector2.new(0.5, 0)
	e.barBack = new("Frame", { BackgroundColor3 = Color3.fromRGB(15, 15, 15), BorderSizePixel = 0, Visible = false }, layer)
	e.barFill = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), BackgroundColor3 = COLOR_GOOD, BorderSizePixel = 0 }, e.barBack)
	e.bones = {}
	e.tracer = newLine(layer)
	return e
end

local function hideEntry(e)
	e.box.Visible = false
	e.name.Visible = false
	e.dist.Visible = false
	e.barBack.Visible = false
	e.tracer.Visible = false
	for _, line in e.bones do
		line.Visible = false
	end
end

local function destroyEntry(e)
	e.box:Destroy()
	e.name:Destroy()
	e.dist:Destroy()
	e.barBack:Destroy()
	e.tracer:Destroy()
	for _, line in e.bones do
		line:Destroy()
	end
	if e.highlight then
		e.highlight:Destroy()
	end
end

local function targetColor(target)
	if target.boss then
		return COLOR_BOSS
	end
	if not Settings.espStateColors then
		return COLOR_NORMAL
	end
	local character = target.model
	if stateFlag(character, "Knocked") then
		return COLOR_KNOCKED
	end
	local humanoid = target.humanoid
	if humanoid.MaxHealth > 0 and humanoid.Health / humanoid.MaxHealth < LOW_HEALTH then
		return COLOR_LOW
	end
	if stateFlag(character, "PVP") then
		return COLOR_PVP
	end
	return COLOR_NORMAL
end

local function updateEsp(targets, cam, viewport, camPos)
	local seen = {}
	for _, target in targets do
		local wanted = (if target.boss then Settings.espBosses else Settings.espPlayers)
		if wanted then
			local distance = (target.root.Position - camPos).Magnitude
			if distance <= Settings.espMaxDist or target.boss then
				seen[target.model] = true
				local e = Visuals.entries[target.model]
				if not e then
					e = createEntry()
					Visuals.entries[target.model] = e
				end
				local color = targetColor(target)
				local rootPos = target.root.Position
				local size = Hitbox.extents(target.model, target.root)
				local half = size.Y / 2
				local top = project(cam, rootPos + Vector3.new(0, half, 0))
				local bottom = project(cam, rootPos - Vector3.new(0, half, 0))
				local sideOffset = cam.CFrame.RightVector * (math.max(size.X, size.Z) / 2)
				local left, right = project(cam, rootPos - sideOffset), project(cam, rootPos + sideOffset)
				if not (top and bottom and left and right) then
					hideEntry(e)
				else
					local height = math.abs(bottom.Y - top.Y)
					local width = math.max(math.abs(right.X - left.X), height * 0.3)
					local centerX = (top.X + bottom.X) / 2
					if Settings.espBoxes then
						e.box.Position = UDim2.fromOffset(centerX - width / 2, top.Y)
						e.box.Size = UDim2.fromOffset(width, height)
						e.boxStroke.Color = color
						e.box.Visible = true
					else
						e.box.Visible = false
					end
					if Settings.espNames then
						e.name.Position = UDim2.fromOffset(centerX, top.Y - 2)
						e.name.Text = target.name
						e.name.TextColor3 = color
						e.name.Visible = true
					else
						e.name.Visible = false
					end
					if Settings.espDistance then
						e.dist.Position = UDim2.fromOffset(centerX, bottom.Y + 2)
						e.dist.Text = string.format("%d m", math.floor(distance + 0.5))
						e.dist.Visible = true
					else
						e.dist.Visible = false
					end
					if Settings.espHealth then
						local max = target.humanoid.MaxHealth
						local fraction = if max > 0 then math.clamp(target.humanoid.Health / max, 0, 1) else 0
						e.barBack.Position = UDim2.fromOffset(centerX - width / 2 - 6, top.Y)
						e.barBack.Size = UDim2.fromOffset(3, height)
						e.barFill.Size = UDim2.fromScale(1, fraction)
						e.barFill.BackgroundColor3 = COLOR_LOW:Lerp(COLOR_GOOD, fraction)
						e.barBack.Visible = true
					else
						e.barBack.Visible = false
					end
					if Settings.espTracers then
						setLine(e.tracer, Vector2.new(viewport.X / 2, viewport.Y), Vector2.new(centerX, bottom.Y), 1)
						e.tracer.BackgroundColor3 = color
					else
						e.tracer.Visible = false
					end
					if Settings.espSkeleton then
						local pairs_ = if target.model:FindFirstChild("UpperTorso") then BONES_R15 else BONES_R6
						for index, pair in pairs_ do
							local line = e.bones[index]
							if not line then
								line = newLine(Visuals.layer)
								e.bones[index] = line
							end
							local a, b = target.model:FindFirstChild(pair[1]), target.model:FindFirstChild(pair[2])
							local pa = a and a:IsA("BasePart") and project(cam, a.Position)
							local pb = b and b:IsA("BasePart") and project(cam, b.Position)
							if pa and pb then
								setLine(line, pa, pb, 1.5)
								line.BackgroundColor3 = color
							else
								line.Visible = false
							end
						end
					else
						for _, line in e.bones do
							line.Visible = false
						end
					end
				end
				if Settings.espChams then
					if not e.highlight or e.highlight.Parent ~= target.model then
						if e.highlight then
							e.highlight:Destroy()
						end
						e.highlight = new("Highlight", {
							Adornee = target.model, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
							FillTransparency = 0.6, OutlineTransparency = 0,
						}, target.model)
					end
					e.highlight.FillColor = color
					e.highlight.OutlineColor = color
				elseif e.highlight then
					e.highlight:Destroy()
					e.highlight = nil
				end
			end
		end
	end
	for model, e in Visuals.entries do
		if not seen[model] then
			destroyEntry(e)
			Visuals.entries[model] = nil
		end
	end
end

---------------------------------------------------------------- Combat visuals
-- Opponents that can take damage: other players and the bosses. Dead humanoids stay in the list on purpose,
-- so the hit that kills is shown as well (a dead target drops out of the ESP list in the same frame).
local function damageSources()
	local list = {}
	for _, other in Players:GetPlayers() do
		local character = other ~= player and other.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and root:IsA("BasePart") then
			table.insert(list, { model = character, humanoid = humanoid, root = root, color = COLOR_LOW })
		end
	end
	local folder = workspace:FindFirstChild(BOSS_FOLDER)
	if folder then
		for _, model in folder:GetChildren() do
			local humanoid = model:IsA("Model") and model:FindFirstChildOfClass("Humanoid")
			local root = humanoid and (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart)
			if humanoid and root then
				table.insert(list, { model = model, humanoid = humanoid, root = root, color = COLOR_BOSS })
			end
		end
	end
	return list
end

-- Whether your own character is in the middle of an attack. The game keeps that in its AttackState module (read only:
-- CanAttack is false during M1, heavy, shove, slam and stomp). Returns nil if the module cannot be read.
local function attackActive()
	local state = Visuals.attackState
	if not state and os.clock() - (Visuals.attackTried or -10) > 5 then
		Visuals.attackTried = os.clock() -- the module may not be loaded yet, so look again every few seconds
		local ok, module = pcall(function()
			return require(ReplicatedStorage.Client.Combat.AttackState)
		end)
		if ok and typeof(module) == "table" and typeof(module.Active) == "table" then
			Visuals.attackState = module
		end
		state = Visuals.attackState
	end
	if not state then
		return nil
	end
	local active = state.Active
	return active.CanAttack == false or active.CurrentM1 ~= nil or active.CurrentAction ~= nil
end

local function updateHitNumbers(cam)
	local seenNow = {}
	if Settings.hitNumbers then
		local now = os.clock()
		local character = player.Character
		local myRoot = character and character:FindFirstChild("HumanoidRootPart")
		local attacking = attackActive()
		if attacking then
			Visuals.lastAttack = now
		end
		-- only damage that lands while you are attacking counts as yours; without a readable attack state, reach alone decides
		local mayCount = myRoot ~= nil and (attacking == nil or now - Visuals.lastAttack <= HIT_ATTACK_GRACE)
		for _, source in damageSources() do
			local humanoid = source.humanoid
			local health = humanoid.Health
			seenNow[humanoid] = true
			local last = Visuals.healthSeen[humanoid]
			Visuals.healthSeen[humanoid] = health
			local lost = if last then last - health else 0
			if lost >= 0.01 and mayCount and #Visuals.floats < HIT_MAX_FLOATS then
				local offset = source.root.Position - myRoot.Position
				local distance = offset.Magnitude
				local ahead = distance < 1 or myRoot.CFrame.LookVector:Dot(offset / distance) > -0.2
				if distance <= HIT_REACH and ahead then
					local size = math.clamp(28 + lost * 0.5, 28, 52)
					local text = new("TextLabel", {
						BackgroundTransparency = 1, AnchorPoint = CENTER, Size = UDim2.fromOffset(160, 60),
						FontFace = HIT_FONT, TextSize = size, TextColor3 = source.color,
						TextStrokeTransparency = 0, TextStrokeColor3 = Color3.new(0, 0, 0),
						Text = if lost >= 0.95 then "-" .. tostring(math.floor(lost + 0.5)) else string.format("-%.1f", lost),
						Visible = false,
					}, Visuals.layer)
					table.insert(Visuals.floats, {
						label = text, born = now, size = size, jitter = math.random(-30, 30),
						position = source.root.Position + Vector3.new(0, Hitbox.extents(source.model, source.root).Y / 2 + 0.6, 0),
					})
				end
			end
		end
	end
	for humanoid in Visuals.healthSeen do
		if not seenNow[humanoid] then
			Visuals.healthSeen[humanoid] = nil
		end
	end
	local now = os.clock()
	for index = #Visuals.floats, 1, -1 do
		local item = Visuals.floats[index]
		local age = now - item.born
		if age > HIT_LIFETIME then
			item.label:Destroy()
			table.remove(Visuals.floats, index)
		else
			local point = project(cam, item.position + Vector3.new(0, age * 3.2, 0))
			if point then
				local fade = math.clamp((age - 0.8) / (HIT_LIFETIME - 0.8), 0, 1)
				item.label.Position = UDim2.fromOffset(point.X + item.jitter, point.Y)
				item.label.TextSize = item.size * (1 + 0.35 * math.max(0, 1 - age / 0.15)) -- short pop when it appears
				item.label.TextTransparency = fade
				item.label.TextStrokeTransparency = fade
				item.label.Visible = true
			else
				item.label.Visible = false
			end
		end
	end
end

---------------------------------------------------------------- HUD visuals
local function updateRadar(cam, targets, myRoot)
	local radar = Visuals.radar
	if not (Settings.radar and myRoot) then
		radar.Visible = false
		return
	end
	local size = Settings.radarSize
	radar.Size = UDim2.fromOffset(size, size)
	radar.Visible = true
	local look = cam.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if forward.Magnitude < 0.01 then
		forward = Vector3.new(0, 0, -1)
	end
	forward = forward.Unit
	local right = Vector3.new(-forward.Z, 0, forward.X) -- 90 degrees clockwise seen from above, y up
	local dots = Visuals.radarDots
	local used = 0
	for _, target in targets do
		local relative = target.root.Position - myRoot.Position
		local x, y = relative:Dot(right), -relative:Dot(forward)
		local scale = (size / 2 - 6) / Settings.radarRange
		local px, py = x * scale, y * scale
		local magnitude = math.sqrt(px * px + py * py)
		local limit = size / 2 - 6
		if magnitude > limit then
			px, py = px / magnitude * limit, py / magnitude * limit
		end
		used += 1
		local dot = dots[used]
		if not dot then
			dot = new("Frame", { AnchorPoint = CENTER, Size = UDim2.fromOffset(6, 6), BorderSizePixel = 0 }, radar)
			new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, dot)
			dots[used] = dot
		end
		dot.Position = UDim2.new(0.5, px, 0.5, py)
		dot.BackgroundColor3 = if target.boss then COLOR_BOSS elseif stateFlag(target.model, "PVP") then COLOR_PVP else COLOR_NORMAL
		local big = if target.boss then 9 else 6
		dot.Size = UDim2.fromOffset(big, big)
		dot.Visible = true
	end
	for index = used + 1, #dots do
		dots[index].Visible = false
	end
end

local function updatePlayerList(targets, camPos)
	local list = Visuals.list
	if not Settings.playerList then
		list.Visible = false
		return
	end
	local now = os.clock()
	if now - Visuals.lastList < 0.2 then
		return
	end
	Visuals.lastList = now
	local items = {}
	for _, target in targets do
		if not target.boss then
			table.insert(items, { target = target, distance = (target.root.Position - camPos).Magnitude })
		end
	end
	table.sort(items, function(a, b)
		return a.distance < b.distance
	end)
	for index, rowData in Visuals.listRows do
		local item = items[index]
		if item then
			local humanoid = item.target.humanoid
			local fraction = if humanoid.MaxHealth > 0 then math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1) else 0
			rowData.name.Text = item.target.name
			rowData.dist.Text = string.format("%d m", math.floor(item.distance + 0.5))
			rowData.fill.Size = UDim2.fromScale(fraction, 1)
			rowData.fill.BackgroundColor3 = COLOR_LOW:Lerp(COLOR_GOOD, fraction)
			rowData.row.Visible = true
		else
			rowData.row.Visible = false
		end
	end
	list.Visible = #items > 0
end

local function updateBossAlert(targets, camPos)
	local present = {}
	for _, target in targets do
		if target.boss then
			present[target.model] = true
			local distance = (target.root.Position - camPos).Magnitude
			if not Visuals.bossSeen[target.model] then
				Visuals.bossSeen[target.model] = true
				if Visuals.scanned and Settings.bossAlert then
					Visuals.showToast("BOSS SPAWNED  -  " .. string.upper(target.name))
				end
			end
			if distance <= BOSS_NEAR_DISTANCE and not Visuals.bossNear[target.model] then
				Visuals.bossNear[target.model] = true
				if Settings.bossAlert then
					Visuals.showToast(string.format("BOSS NEARBY  -  %s  -  %d m", string.upper(target.name), math.floor(distance + 0.5)))
				end
			elseif distance > BOSS_FAR_DISTANCE then
				Visuals.bossNear[target.model] = nil
			end
		end
	end
	for model in Visuals.bossSeen do
		if not present[model] then
			Visuals.bossSeen[model] = nil
			Visuals.bossNear[model] = nil
		end
	end
	Visuals.scanned = true
end

---------------------------------------------------------------- World visuals
local FULLBRIGHT_CLOCK = 14

-- Custom Time drives the whole look of the world from one hour value: sun and moon (ClockTime), light levels,
-- the sky haze (an Atmosphere) and the clouds, so night is dark and dusk is warm instead of only changing brightness.
local BASE_PROPS = { "Brightness", "Ambient", "OutdoorAmbient", "ExposureCompensation", "FogStart", "FogEnd", "ColorShift_Top", "ClockTime" }
local ATMOSPHERE_PROPS = { "Color", "Decay", "Density", "Offset", "Haze", "Glare" }
local CLOUD_PROPS = { "Cover", "Density", "Color", "Enabled" }
local NIGHT_AMBIENT = Color3.fromRGB(34, 40, 66)
local NIGHT_SKY, DAY_SKY, TWILIGHT = Color3.fromRGB(18, 26, 58), Color3.fromRGB(150, 190, 255), Color3.fromRGB(255, 150, 90)
local NIGHT_CLOUD, TWILIGHT_CLOUD = Color3.fromRGB(70, 76, 100), Color3.fromRGB(255, 170, 130)

local function smooth(low, high, x)
	local t = math.clamp((x - low) / (high - low), 0, 1)
	return t * t * (3 - 2 * t)
end

-- day: 0 at night, 1 in full daylight. glow: 1 right at sunrise or sunset, 0 away from it
local function sunState(hour)
	local height = math.sin((hour - 6) / 24 * math.pi * 2)
	return smooth(-0.12, 0.4, height), math.clamp(1 - math.abs(height) / 0.4, 0, 1)
end

local function snapshot(inst, props)
	local values = {}
	for _, prop in props do
		values[prop] = inst[prop]
	end
	return values
end

local function restoreEntry(entry)
	if not entry then
		return
	end
	pcall(function()
		if entry.created then
			entry.inst:Destroy()
		else
			for prop, value in entry.props do
				entry.inst[prop] = value
			end
		end
	end)
end

-- finds the game's own object of that class (and remembers its values) or creates one that is removed again later
local function claim(slot, className, parent, name, props)
	local saved = Visuals.saved
	local entry = saved[slot]
	if entry and entry.inst.Parent then
		return entry.inst
	end
	local existing = parent:FindFirstChildOfClass(className)
	if existing then
		entry = { inst = existing, props = snapshot(existing, props) }
	else
		entry = { inst = new(className, { Name = name }, parent), created = true }
	end
	saved[slot] = entry
	return entry.inst
end

local function applyTimeWorld(day, glow)
	local atmosphere = claim("atmosphere", "Atmosphere", Lighting, "InfinityAtmosphere", ATMOSPHERE_PROPS)
	atmosphere.Color = NIGHT_SKY:Lerp(DAY_SKY, day):Lerp(TWILIGHT, glow * 0.7)
	atmosphere.Decay = NIGHT_SKY:Lerp(Color3.fromRGB(255, 190, 140), day):Lerp(TWILIGHT, glow * 0.6)
	atmosphere.Density = 0.28
	atmosphere.Offset = 0.25
	atmosphere.Haze = 1 + glow * 2.5
	atmosphere.Glare = 0.4 * day
	local clouds = claim("clouds", "Clouds", workspace.Terrain, "InfinityClouds", CLOUD_PROPS)
	clouds.Enabled = true
	clouds.Cover = Settings.cloudCover
	clouds.Density = 0.5 + 0.4 * Settings.cloudCover
	clouds.Color = NIGHT_CLOUD:Lerp(Color3.new(1, 1, 1), day):Lerp(TWILIGHT_CLOUD, glow * 0.6)
end

local function applyLighting()
	local saved = Visuals.saved
	local timeOn, brightOn = Settings.customTime, Settings.fullbright
	if timeOn or brightOn then
		local base = saved.base
		if not base then
			base = snapshot(Lighting, BASE_PROPS)
			saved.base = base
		end
		-- every layer below starts from the values found before the first change
		if timeOn then
			local day, glow = sunState(Settings.timeOfDay)
			Lighting.ClockTime = Settings.timeOfDay
			Lighting.Ambient = NIGHT_AMBIENT:Lerp(base.Ambient, day)
			Lighting.OutdoorAmbient = NIGHT_AMBIENT:Lerp(base.OutdoorAmbient, day)
			Lighting.Brightness = base.Brightness * (0.35 + 0.65 * day)
			Lighting.ExposureCompensation = base.ExposureCompensation - 0.4 * (1 - day)
			Lighting.ColorShift_Top = base.ColorShift_Top:Lerp(TWILIGHT, glow * 0.5)
			applyTimeWorld(day, glow)
		else
			Lighting.ClockTime = FULLBRIGHT_CLOCK
			Lighting.Ambient = base.Ambient
			Lighting.OutdoorAmbient = base.OutdoorAmbient
			Lighting.Brightness = base.Brightness
			Lighting.ExposureCompensation = base.ExposureCompensation
			Lighting.ColorShift_Top = base.ColorShift_Top
		end
		if brightOn then
			Lighting.Brightness = 4
			Lighting.Ambient = Color3.new(1, 1, 1)
			Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
			Lighting.ExposureCompensation = 1
			Lighting.FogStart = 1e6
			Lighting.FogEnd = 1e6
		else
			Lighting.FogStart = base.FogStart
			Lighting.FogEnd = base.FogEnd
		end
	elseif saved.base then
		for prop, value in saved.base do
			Lighting[prop] = value
		end
		saved.base = nil
	end
	if not timeOn then
		restoreEntry(saved.atmosphere)
		restoreEntry(saved.clouds)
		saved.atmosphere, saved.clouds = nil, nil
	end
end

-- applies the world visuals right away (without waiting for the next frame) and reports if frames are not being processed
function Visuals.applyNow()
	local ok, err = pcall(applyLighting)
	if not ok then
		reportError("World", err)
		return
	end
	local before = Visuals.frames
	task.delay(1.5, function()
		if not Janitor.dead and Visuals.frames == before then
			reportError("Visuals", "frame step is not running")
		end
	end)
end

function Visuals.setNoHitFx(on)
	Settings.noHitFx = on
	if not on then
		for _, item in Visuals.postDisabled do
			pcall(function()
				item[1].Enabled = item[2]
			end)
		end
		table.clear(Visuals.postDisabled)
	end
	return true
end

-- No camera shake: the game's CameraShaker class returns a CFrame offset from Update, so every
-- instance is neutralized by wrapping that one method. The original is put back on disable / unload.
function Visuals.setNoShake(on)
	if on then
		if Visuals.shakeOriginal then
			return true
		end
		local packages = ReplicatedStorage:FindFirstChild("Packages")
		local module = packages and packages:FindFirstChild("CameraShaker")
		if not module then
			return false
		end
		local required, class = pcall(require, module)
		if not required or typeof(class) ~= "table" then
			return false
		end
		local original = rawget(class, "Update")
		if typeof(original) ~= "function" then
			return false
		end
		local patched = pcall(function()
			class.Update = function(self, dt)
				original(self, dt)
				return CFrame.new()
			end
		end)
		if not patched then
			return false
		end
		Visuals.shakeOriginal, Visuals.shakeClass = original, class
		return true
	end
	if Visuals.shakeOriginal then
		local class, original = Visuals.shakeClass, Visuals.shakeOriginal
		Visuals.shakeOriginal, Visuals.shakeClass = nil, nil
		pcall(function()
			class.Update = original
		end)
	end
	return true
end

---------------------------------------------------------------- Self visuals (glow, local only)
function Visuals.refreshSelf()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if Visuals.glow then
		Visuals.glow:Destroy()
		Visuals.glow = nil
	end
	if not character or not root then
		return
	end
	if Settings.selfGlow then
		Visuals.glow = new("Highlight", {
			Adornee = character, FillColor = Settings.selfColor, OutlineColor = Settings.selfColor,
			FillTransparency = 0.8, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.Occluded,
		}, character)
	end
end

function Visuals.recolorSelf()
	if Visuals.glow then
		Visuals.glow.FillColor = Settings.selfColor
		Visuals.glow.OutlineColor = Settings.selfColor
	end
end

local function guarded(tag, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		reportError(tag, err)
	end
end

---------------------------------------------------------------- Frame step
function Visuals.step()
	if Janitor.dead or not Visuals.gui then
		return
	end
	Visuals.lastStep = os.clock()
	Visuals.frames += 1
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local viewport = cam.ViewportSize
	local camPos = cam.CFrame.Position
	local character = player.Character
	local myRoot = character and character:FindFirstChild("HumanoidRootPart")
	local gotTargets, targets = pcall(collectTargets)
	if not gotTargets then
		reportError("Visuals targets", targets)
		targets = {}
	end
	guarded("ESP", updateEsp, targets, cam, viewport, camPos)
	guarded("Hit Numbers", updateHitNumbers, cam)
	guarded("Radar", updateRadar, cam, targets, myRoot)
	guarded("Player List", updatePlayerList, targets, camPos)
	guarded("Boss Alert", updateBossAlert, targets, camPos)
	guarded("World", applyLighting)
end

function Visuals.restoreAll()
	pcall(function()
		RunService:UnbindFromRenderStep(ESP_STEP)
	end)
	Settings.fullbright, Settings.customTime = false, false
	pcall(applyLighting)
	Visuals.setNoShake(false)
	Visuals.setNoHitFx(false)
	Settings.selfGlow = false
	pcall(Visuals.refreshSelf)
	for model, e in Visuals.entries do
		pcall(destroyEntry, e)
		Visuals.entries[model] = nil
	end
end
onUnload(Visuals.restoreAll)

---------------------------------------------------------------- Hitbox
-- Enlarges the HumanoidRootPart of other players on this client only. The game's swing detection
-- (Combat/Hitboxes.lua: RaycastHitboxV4 rays against workspace.Live) hits that part and reports it with
-- CombatService.HitReport(Seq, part, position), so a larger root part is reached from further away.
-- What the server accepts is not visible in the dump; a refused hit comes back as CombatService.HitRejected.
-- No fixed distance cap: the reach the server can still accept comes from the game's own config
-- (ReplicatedStorage.Shared.Config.Combat.Reach: Bare / Weapon / LagAllowance / MotionLead / MaxMotionAllowance).
-- Assumed rule (the server code is not in the dump): attacker root to victim root <= reach + lag + motion allowance.
-- A hit beyond that is dropped by the server ("HIT DROPPED" in the game's Debug view), so players out of range are left alone.
Hitbox.REACH_GUARD = true
-- How the game detects a hit (Packages/Solvers/Attachment.lua): every frame a ray starts at each DmgPoint (hand / weapon)
-- and runs one frame of movement ahead; a ray that starts INSIDE a part never hits that part. The box is therefore fitted
-- per enemy: its near face, measured along the line from your root to him, sits FACE_MARGIN beyond the farthest DmgPoint
-- projected on that line. The fit cannot be removed: one fixed size puts the face on that line at one distance only, so it
-- would connect at one range and miss everywhere else. Hitbox Size caps the box half-extent in studs.
Hitbox.FACE_MARGIN = 0.1 -- studs the near face sits ahead of the farthest attack point; uncalibrated
Hitbox.FACE_FLOOR = 2.0 -- studs, used while no DmgPoint is loaded (spawn, no weapon); uncalibrated
Hitbox.DOWN_LIFT = 4.0 -- studs the box is stretched upward for players on the ground so the hand crosses its top; uncalibrated
-- Size Scaling only adds: far enemies get up to +SCALE_BOOST of the size, near ones keep the plain size, so it can never weaken the hitbox
Hitbox.SCALE_BOOST = 0.5 -- uncalibrated
Hitbox.SCALE_FAR = 30 -- distance for the full boost when the game config cannot be read; uncalibrated
-- Smart Mode only leaves a player alone after he has been down this long, so a dash or a flip cannot switch the hitbox off
Hitbox.DOWN_DEBOUNCE = 0.2 -- seconds; uncalibrated
-- Visuals: every player gets a client-side box (a part under the camera, not in the characters, no collision, no queries),
-- the real root part is never tinted, so no block shows up inside the upper body. The box is only drawn when it is clearly
-- bigger than the body; players the server would not accept a hit on get a fainter box.
Hitbox.VISUAL_MARGIN = 0.5 -- studs the box must exceed the root part by before it is drawn
Hitbox.IDLE_FADE = 0.2 -- extra transparency of boxes on players that are out of reach, on your party or down
Hitbox.LYING_UP = 0.5 -- root UpVector.Y below this counts as lying on the ground (Smart Mode); uncalibrated
Hitbox.DOWN_STATES = {
	[Enum.HumanoidStateType.Ragdoll] = true, [Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Physics] = true, [Enum.HumanoidStateType.Dead] = true,
}

Hitbox.cache, Hitbox.seen, Hitbox.seenPlayers, Hitbox.proxies, Hitbox.lastPrune, Hitbox.lastStep = {}, {}, {}, {}, 0, 0
Hitbox.handPoints, Hitbox.handScan, Hitbox.handCharacter = {}, 0, nil
Hitbox.lastRejectAt = -math.huge
Hitbox.STEP_NAME, Hitbox.LATE_NAME = "InfinityHitboxStep", "InfinityHitboxLate"

-- Body size of a character with its root part at the original size (the ESP box must not grow with the hitbox).
-- Measured at most every 0.4 s per player: shrinking and regrowing the root part costs a physics update each time.
function Hitbox.extents(model, root)
	local e = Hitbox.entries[root]
	if not (e and e.set) or e.set == e.orig then
		return model:GetExtentsSize()
	end
	local now = os.clock()
	if not e.extents or now - e.extentsAt > 0.4 then
		root.Size = e.orig
		e.extents = model:GetExtentsSize()
		root.Size = e.set
		e.extentsAt = now
	end
	return e.extents
end

function Hitbox.paintStatus()
	local label = Hitbox.statusLabel
	if not label or not label.Parent then
		return
	end
	local text = "Status: Inactive - 0 affected players"
	if Settings.hitbox then
		text = string.format("Status: Active - %d affected player%s", Hitbox.count, if Hitbox.count == 1 then "" else "s")
		if Hitbox.lastReject and os.clock() - Hitbox.lastRejectAt < 8 then
			text ..= " | dropped: " .. string.sub(Hitbox.lastReject, 1, 40)
		end
	end
	if text ~= Hitbox.lastStatus then
		Hitbox.lastStatus = text
		label.Text = text
	end
end

-- Knocked, a ragdoll-type humanoid state, or a body lying flat
function Hitbox.isDown(character, humanoid, root)
	if stateFlag(character, "Knocked") then
		return true
	end
	if Hitbox.DOWN_STATES[humanoid:GetState()] then
		return true
	end
	return root.CFrame.UpVector.Y < Hitbox.LYING_UP
end

-- Returns true when the root part ended up larger than its original size.
-- Every other player gets an entry while the hitbox is on; size 0 keeps his original size.
-- size is a full Size vector, or nil to put the original size back. Its near face is what the fit computed; the world
-- up axis may be stretched for players on the ground. CanQuery is forced on while enlarged: a ragdolled root that a
-- server-side script made non-queryable would otherwise never be hit by the game's rays.
function Hitbox.apply(root, size)
	local e = Hitbox.entries[root]
	if not e then
		e = { orig = root.Size, set = nil, extents = nil, extentsAt = 0, touched = false, canCollide = true, canTouch = true, canQuery = true }
		Hitbox.entries[root] = e
	elseif e.set and (root.Size - e.set).Magnitude > 0.01 then
		e.orig = root.Size -- something else resized it (the game rescaled the character): that is the new original
		e.extents = nil
	end
	local want = e.orig
	if size then
		want = Vector3.new(
			math.max(size.X, e.orig.X),
			math.max(size.Y, e.orig.Y),
			math.max(size.Z, e.orig.Z)
		)
	end
	if (root.Size - want).Magnitude > 0.001 then
		root.Size = want
	end
	e.set = want
	local enlarged = (want - e.orig).Magnitude > 0.001
	-- an enlarged box must not push anyone or trigger touch zones; the flags are only touched while it is enlarged
	if enlarged then
		if not e.touched then
			e.canCollide, e.canTouch, e.canQuery, e.touched = root.CanCollide, root.CanTouch, root.CanQuery, true
		end
		if root.CanCollide then
			root.CanCollide = false
		end
		if root.CanTouch then
			root.CanTouch = false
		end
		if not root.CanQuery then
			root.CanQuery = true
		end
	elseif e.touched then
		root.CanCollide, root.CanTouch, root.CanQuery, e.touched = e.canCollide, e.canTouch, e.canQuery, false
	end
	return enlarged
end

function Hitbox.restore(root, e)
	pcall(function()
		root.Size = e.orig
		if e.touched then
			root.CanCollide, root.CanTouch, root.CanQuery = e.canCollide, e.canTouch, e.canQuery
		end
	end)
end

function Hitbox.hideProxy(other)
	local proxy = Hitbox.proxies[other]
	if proxy and proxy.part.Parent then
		proxy.part.Parent = nil
	end
end

function Hitbox.dropProxy(other)
	local proxy = Hitbox.proxies[other]
	if proxy then
		Hitbox.proxies[other] = nil
		pcall(function()
			proxy.part:Destroy()
		end)
	end
end

-- Draws (or updates) the box of one player; boxSize is the full size, affected = the hitbox is really applied to him
function Hitbox.showProxy(other, root, boxSize, affected)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local proxy = Hitbox.proxies[other]
	if not proxy then
		proxy = {
			part = new("Part", {
				Name = "HitboxView", Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false,
				CastShadow = false, Massless = true, Locked = true, Material = Enum.Material.SmoothPlastic,
			}, nil),
		}
		Hitbox.proxies[other] = proxy
	end
	proxy.root = root
	local part = proxy.part
	if (part.Size - boxSize).Magnitude > 0.001 then
		part.Size = boxSize
	end
	local alpha = if affected then Settings.hitboxAlpha else math.min(0.95, Settings.hitboxAlpha + Hitbox.IDLE_FADE)
	if math.abs(part.Transparency - alpha) > 0.001 then
		part.Transparency = alpha
	end
	if part.Color ~= Settings.hitboxColor then
		part.Color = Settings.hitboxColor
	end
	part.CFrame = root.CFrame
	if part.Parent ~= camera then
		-- a part the game destroyed (it cleared the camera's children) cannot be parented again: build a new one next frame
		if not pcall(function()
			part.Parent = camera
		end) then
			Hitbox.dropProxy(other)
		end
	end
end

-- Runs again late in the frame and on Heartbeat: the boxes follow the root parts as they are right before drawing
function Hitbox.reassert()
	if not Settings.hitbox then
		return
	end
	for _, proxy in Hitbox.proxies do
		local root = proxy.root
		if root and root.Parent and proxy.part.Parent then
			proxy.part.CFrame = root.CFrame
		end
	end
end

function Hitbox.clear()
	for root, e in Hitbox.entries do
		Hitbox.restore(root, e)
		Hitbox.entries[root] = nil
	end
	for other in Hitbox.proxies do
		Hitbox.dropProxy(other)
	end
	table.clear(Hitbox.seen)
	Hitbox.count = 0
	Hitbox.paintStatus()
end

function Hitbox.reachConfig()
	if Hitbox.reachCfg == nil then
		local ok, cfg = pcall(function()
			return require(ReplicatedStorage:WaitForChild("Shared", 2).Config.Combat).Reach
		end)
		local usable = ok and typeof(cfg) == "table" and typeof(cfg.Bare) == "number" and typeof(cfg.Weapon) == "number"
		Hitbox.reachCfg = if usable then cfg else false
	end
	return Hitbox.reachCfg
end

-- Reach plus lag allowance of the local player right now (weapon in hand or bare), nil when the config is unreadable
function Hitbox.baseBudget(myCharacter)
	local cfg = Hitbox.reachConfig()
	if not cfg then
		return nil
	end
	local weapon = myCharacter:GetAttribute("Weapon")
	local reach = if (typeof(weapon) == "string" and weapon ~= "") then cfg.Weapon else cfg.Bare
	return reach + (cfg.MaxLagAllowance or cfg.LagAllowance or 0)
end

function Hitbox.motionAllowance(root)
	local cfg = Hitbox.reachCfg
	if not cfg then
		return 0
	end
	return math.min(cfg.MaxMotionAllowance or 0, root.AssemblyLinearVelocity.Magnitude * (cfg.MotionLead or 0))
end

-- Refreshes the list of your own attack points (the game's DmgPoint attachments on hands and weapon) four times a
-- second: equipping a weapon swaps the point set, and a stale set puts the face at the wrong distance
function Hitbox.scanHands(myCharacter, now)
	local points = Hitbox.handPoints
	if myCharacter ~= Hitbox.handCharacter or now - Hitbox.handScan > 0.25 then
		Hitbox.handCharacter, Hitbox.handScan = myCharacter, now
		table.clear(points)
		for _, descendant in myCharacter:GetDescendants() do
			if descendant.Name == "DmgPoint" and descendant:IsA("Attachment") and not descendant:IsA("Bone") then
				table.insert(points, descendant)
			end
		end
	end
	return points
end

-- Distance from your root at which the near face of the box has to sit. The game casts from every DmgPoint one frame of
-- movement ahead (Packages/Solvers/Attachment.lua: origin = current WorldPosition, direction = current - last), so the
-- face has to be just AHEAD of the farthest attack point along the line to the target. A ray that starts inside a part
-- never hits that part, which is why the old 0.9 x reach put the face behind the hand and most swings started inside.
function Hitbox.faceTarget(myRoot, direction)
	local origin = myRoot.Position
	local reach = 0
	for index = #Hitbox.handPoints, 1, -1 do
		local point = Hitbox.handPoints[index]
		if point.Parent then
			reach = math.max(reach, (point.WorldPosition - origin):Dot(direction))
		else
			table.remove(Hitbox.handPoints, index)
		end
	end
	return math.max(reach, Hitbox.FACE_FLOOR) + Hitbox.FACE_MARGIN
end

-- Local axis of the root that points most upwards in the world: the box is stretched along it for players on the ground
function Hitbox.upAxis(root)
	local cf = root.CFrame
	local x, y, z = math.abs(cf.RightVector.Y), math.abs(cf.UpVector.Y), math.abs(cf.LookVector.Y)
	if y >= x and y >= z then
		return "Y"
	elseif x >= z then
		return "X"
	end
	return "Z"
end

-- The game's running swing (a Tracer) while an M1 or a special is out, nil when idle, false when AttackState cannot be
-- read. Only "idle" is used: while idle the box keeps its size (walking must not pulse it); every swing frame refits,
-- because the near face has to stay just ahead of the moving hand or the rays start inside the box.
function Hitbox.swingKey()
	local state = Visuals.attackState
	if not state then
		local ok, module = pcall(function()
			return require(ReplicatedStorage.Client.Combat.AttackState)
		end)
		if ok and typeof(module) == "table" and typeof(module.Active) == "table" then
			Visuals.attackState = module
			state = module
		end
	end
	if not state then
		return false
	end
	local active = state.Active
	return active.CurrentM1 or active.CurrentAction
end

-- The game tells the client why it dropped a hit (CombatService.HitRejected, the reason string); it is shown in the status line
function Hitbox.listenRejects()
	pcall(function()
		local remotes = require(ReplicatedStorage:WaitForChild("Shared", 2).Net.Remotes)
		Hitbox.rejectConnection = remotes.Client("CombatService").HitRejected:Connect(function(reason)
			Hitbox.lastReject, Hitbox.lastRejectAt = tostring(reason), os.clock()
		end)
	end)
end

-- Root part and humanoid of a player, looked up once per character instead of every frame
function Hitbox.resolve(other)
	local character = other.Character
	if not character then
		Hitbox.cache[other] = nil
		return nil
	end
	local c = Hitbox.cache[other]
	if c and c.character == character and c.root.Parent and c.humanoid.Parent then
		return c
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		Hitbox.cache[other] = nil
		return nil
	end
	c = { character = character, root = root, humanoid = humanoid }
	Hitbox.cache[other] = c
	return c
end

function Hitbox.step()
	if Janitor.dead then
		return
	end
	local now = os.clock()
	Hitbox.lastStep = now
	if not Settings.hitbox then
		if next(Hitbox.entries) or next(Hitbox.proxies) or Hitbox.count ~= 0 then
			Hitbox.clear()
		end
		Hitbox.paintStatus()
		return
	end
	-- Without a root of your own (respawning) nobody gets enlarged and the boxes stay where they are
	local myCharacter = player.Character
	local myRoot = myCharacter and myCharacter:FindFirstChild("HumanoidRootPart")
	local myPosition = myRoot and myRoot.Position
	local myParty = player:GetAttribute("PartyOwner") or 0
	local baseBudget = if myPosition and Hitbox.REACH_GUARD then Hitbox.baseBudget(myCharacter) else nil
	if myCharacter then
		Hitbox.scanHands(myCharacter, now)
	end
	local seen, seenPlayers = Hitbox.seen, Hitbox.seenPlayers
	table.clear(seen)
	table.clear(seenPlayers)
	-- false means the combat state is unreadable: treat it like a swing so the box refits every frame instead of freezing
	local swinging = Hitbox.swingKey() ~= nil
	local count = 0
	for _, other in Players:GetPlayers() do
		local c = if other ~= player then Hitbox.resolve(other) else nil
		if c and c.humanoid.Health > 0 then
			local root = c.root
			local want, visual, affected, half = nil, nil, false, nil
			if myPosition and Settings.hitboxSize > 0 then
				local offset = root.Position - myPosition
				local distance = offset.Magnitude
				local direction = if distance > 0.01 then offset / distance else Vector3.new(0, 0, 1)
				local budget = if baseBudget then baseBudget + Hitbox.motionAllowance(root) else nil
				local down = Hitbox.isDown(c.character, c.humanoid, root)
				if Settings.hitboxSmart and down then
					c.downSince = c.downSince or now
					down = now - c.downSince >= Hitbox.DOWN_DEBOUNCE
				else
					c.downSince = nil
				end
				local skip = (budget ~= nil and distance > budget)
					or (Settings.hitboxTeamCheck and myParty ~= 0 and other:GetAttribute("PartyOwner") == myParty)
					or (Settings.hitboxSmart and down)
				local reachCap = Settings.hitboxSize
				if Settings.hitboxScaling then
					reachCap *= 1 + Hitbox.SCALE_BOOST * math.clamp(distance / (budget or Hitbox.SCALE_FAR), 0, 1)
				end
				-- Face fit: the near face has to sit just beyond the hand, so the ray that starts at the hand crosses it in
				-- the frame of the swing. h = m * (distance - face) puts it at 'face' along the line, where m is the largest
				-- axis component of the line. Size is in the ROOT's local frame, so the components have to be taken there:
				-- with world components a yawed victim gets a box that is too big and the face slips behind the hand again.
				local face = Hitbox.FACE_FLOOR + Hitbox.FACE_MARGIN
				local localLine = root.CFrame:VectorToObjectSpace(direction)
				local lx, ly, lz = math.abs(localLine.X), math.abs(localLine.Y), math.abs(localLine.Z)
				local m = math.max(lx, ly, lz)
				half = math.min(math.max(0, distance - face), reachCap)
				half = math.floor(half * 4 + 0.5) / 4 -- 0.25 stud steps
				local full = half * 2
				local size = Vector3.new(full, full, full)
				if down then
					-- a player on the ground lies below the swing; the box is stretched along the root's world-up axis so the
					-- hand still crosses its top. A dominant axis is left alone: stretching it would move the near face toward
					-- you, behind the hand. DOWN_LIFT is uncalibrated and used only for players on the floor.
					local axis = Hitbox.upAxis(root)
					local dominant = if lx >= ly and lx >= lz then "X" elseif ly >= lz then "Y" else "Z"
					if axis ~= dominant then
						local lift = math.max(full, Hitbox.DOWN_LIFT * 2)
						if axis == "X" then
							size = Vector3.new(lift, full, full)
						elseif axis == "Z" then
							size = Vector3.new(full, full, lift)
						else
							size = Vector3.new(full, lift, full)
						end
					end
				end
				visual = size
				affected = not skip
				if affected then
					want = size
				end
			end
			local applied = Hitbox.apply(root, want)
			if applied then
				count += 1
			end
			local entry = Hitbox.entries[root]
			if entry and half then
				entry.half = half
			end
			seen[root] = true
			seenPlayers[other] = true
			-- a box the server would not take (out of reach, party, down) is still shown, just fainter: it is only a preview
			local boxSize = if applied and entry then entry.set else visual
			if Settings.hitboxVisuals and boxSize then
				local orig = if entry then entry.orig else root.Size
				local over = boxSize - orig
				if math.max(over.X, over.Y, over.Z) > Hitbox.VISUAL_MARGIN then
					Hitbox.showProxy(other, root, boxSize, affected)
				else
					Hitbox.hideProxy(other)
				end
			else
				Hitbox.hideProxy(other)
			end
		end
	end
	for root, e in Hitbox.entries do
		if not seen[root] then
			Hitbox.restore(root, e)
			Hitbox.entries[root] = nil
		end
	end
	for other in Hitbox.proxies do
		if not seenPlayers[other] then
			Hitbox.dropProxy(other)
		end
	end
	if now - Hitbox.lastPrune > 5 then
		Hitbox.lastPrune = now
		for other in Hitbox.cache do
			if not other.Parent then
				Hitbox.cache[other] = nil
			end
		end
	end
	Hitbox.count = count
	Hitbox.paintStatus()
end

function Hitbox.toggle()
	Settings.hitbox = not Settings.hitbox
	if not Settings.hitbox then
		Hitbox.clear()
	end
	if Hitbox.syncToggle then
		Hitbox.syncToggle(Settings.hitbox)
	end
	if Hud then
		Hud.refresh()
	end
	Hitbox.paintStatus()
end

-- Hotkey through ContextActionService like the menu and panic keys; the key is passed on while a key is being re-bound
function Hitbox.bindKey()
	pcall(function()
		ContextActionService:UnbindAction("InfinityHitbox")
	end)
	local key = Settings.hitboxKey
	if not key then
		return
	end
	pcall(function()
		ContextActionService:BindActionAtPriority("InfinityHitbox", function(_, inputState)
			if Hitbox.capturing or (Hitbox.blocked and Hitbox.blocked()) then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				Hitbox.toggle()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, key)
	end)
end

function Hitbox.restoreAll()
	Settings.hitbox = false
	pcall(function()
		if Hitbox.rejectConnection then
			Hitbox.rejectConnection:Disconnect()
			Hitbox.rejectConnection = nil
		end
	end)
	pcall(function()
		RunService:UnbindFromRenderStep(Hitbox.STEP_NAME)
		RunService:UnbindFromRenderStep(Hitbox.LATE_NAME)
	end)
	Hitbox.syncToggle, Hitbox.blocked, Hitbox.statusLabel = nil, nil, nil
	pcall(function()
		ContextActionService:UnbindAction("InfinityHitbox")
	end)
	Hitbox.clear()
end
onUnload(Hitbox.restoreAll)
Hitbox.listenRejects()

-- First in the render step, so the part sizes are set before the camera, the game's own render code and the
-- Heartbeat that casts the swing rays. Heartbeat only takes over if the render step stalls.
function Hitbox.bindStep()
	pcall(function()
		RunService:UnbindFromRenderStep(Hitbox.STEP_NAME)
		RunService:UnbindFromRenderStep(Hitbox.LATE_NAME)
	end)
	local bound, err = pcall(function()
		RunService:BindToRenderStep(Hitbox.STEP_NAME, Enum.RenderPriority.First.Value, function()
			guarded("Hitbox", Hitbox.step)
		end)
		RunService:BindToRenderStep(Hitbox.LATE_NAME, Enum.RenderPriority.Last.Value, function()
			guarded("Hitbox late", Hitbox.reassert)
		end)
	end)
	if not bound then
		reportError("Hitbox bind", err)
	end
end
Hitbox.bindStep()
connectTracked(RunService.Heartbeat, function()
	if os.clock() - Hitbox.lastStep > 0.25 then
		guarded("Hitbox", Hitbox.step)
	end
	guarded("Hitbox late", Hitbox.reassert)
end)

---------------------------------------------------------------- Ladebildschirm
local function runLoadingScreen()
	local fxGui = makeGui("InfinityLoading_FX", Enum.ScreenInsets.None, 1000)
	local hudGui = makeGui("InfinityLoading_HUD", Enum.ScreenInsets.CoreUISafeInsets, 1001)
	local outroGui = makeGui("InfinityLoading_Outro", Enum.ScreenInsets.None, 1002)

	---------------------------------------------------------------- Hintergrund + Warp-Sterne
	frame({ Name = "Backdrop", BackgroundColor3 = BLACK, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, fxGui)

	local starLayer = frame({ Name = "Stars", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, fxGui)
	local STAR_COUNT = 70
	local stars = {}

	local function resetStar(star, anywhere)
		star.angle = math.random() * math.pi * 2
		star.dist = if anywhere then math.random() else math.random() * 0.06
		star.speed = 0.12 + math.random() * 0.35
	end

	for i = 1, STAR_COUNT do
		local star = {
			frame = frame({ AnchorPoint = CENTER, BackgroundTransparency = 1, ZIndex = 2 }, starLayer),
		}
		resetStar(star, true)
		stars[i] = star
	end

	---------------------------------------------------------------- Bühne (skaliert)
	local stage, stageScale = scaledRoot(fxGui, 3)

	local TAU = math.pi * 2

	-- Radar-Strahl: dreht sich um das Emblem, lässt Sterne aufleuchten und schickt pro Umdrehung eine Welle los
	local RADAR_SWEEP = math.rad(26) -- so weit hinter dem Strahl leuchten Sterne nach
	local PING_TIME = 1.6
	local radar = frame({
		Name = "Radar",
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0.5, SYMBOL_Y),
		Size = UDim2.fromOffset(2, 2),
		Visible = not REDUCED,
		ZIndex = 1,
	}, stage)
	local radarParts = {}
	local function ray(angle, thickness, opacity, seq)
		-- Jeder Strahl hat einen eigenen Drehpunkt in der Emblem-Mitte
		local pivot = frame({ BackgroundTransparency = 1, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(2, 2), Rotation = angle, ZIndex = 1 }, radar)
		local beam = frame({
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.5, 270, 0.5, 0),
			Size = UDim2.fromOffset(2000, thickness),
			BackgroundTransparency = 1,
			ZIndex = 1,
		}, pivot)
		new("UIGradient", { Transparency = seq }, beam)
		table.insert(radarParts, { inst = beam, opacity = opacity })
	end
	local BEAM_FADE = nseq({ { 0, 0 }, { 0.35, 0.55 }, { 1, 1 } })
	local WAKE_FADE = nseq({ { 0, 0 }, { 0.3, 0.7 }, { 0.6, 1 }, { 1, 1 } })
	ray(0, 14, 0.07, BEAM_FADE) -- weicher Schein
	ray(0, 2, 0.8, BEAM_FADE) -- Strahl
	for k = 1, 18 do
		ray(-k * 1.45, 1, 0.3 * (1 - k / 19) ^ 1.5, WAKE_FADE) -- Nachleuchten als Fächer
	end
	local pings = {}
	for k = 1, 2 do
		local ring = frame({ BackgroundTransparency = 1, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(372, 372), ZIndex = 1 }, radar)
		round(ring)
		pings[k] = { ring = ring, stroke = new("UIStroke", { Color = WHITE, Thickness = 3 - k, Transparency = 1 }, ring) }
	end

	-- Korona: weiche Lichtringe, die vom Rand der dunklen Kernscheibe nach außen ausklingen
	local glow = frame({
		Name = "Glow",
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0.5, SYMBOL_Y),
		Size = UDim2.fromOffset(640, 640),
		ZIndex = 1,
	}, stage)
	local glowScale = new("UIScale", {}, glow)
	for i = 1, 14 do
		local d = 2 * (185 + 135 * (i / 14) ^ 1.5)
		local c = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(d, d), ZIndex = 1 }, glow)
		round(c)
		fadeIn("rings", c, "BackgroundTransparency", 0.978)
	end
	local coreDisc = frame({
		Name = "Core",
		BackgroundColor3 = BLACK,
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0.5, SYMBOL_Y),
		Size = UDim2.fromOffset(364, 364),
		ZIndex = 2,
	}, stage)
	round(coreDisc)
	fadeIn("rings", coreDisc, "BackgroundTransparency", 0.12)

	-- Ringe
	local ringHolder = frame({
		Name = "Rings",
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0.5, SYMBOL_Y),
		Size = UDim2.fromOffset(540, 540),
		ZIndex = 3,
	}, stage)
	local ringScale = new("UIScale", { Scale = 0.85 }, ringHolder)

	local function strokeRing(diameter, thickness, target, seq)
		local ring = frame({
			BackgroundTransparency = 1,
			AnchorPoint = CENTER,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(diameter, diameter),
			ZIndex = 3,
		}, ringHolder)
		round(ring)
		local stroke = new("UIStroke", { Color = WHITE, Thickness = thickness, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, ring)
		fadeIn("rings", stroke, "Transparency", target)
		if seq then
			new("UIGradient", { Transparency = seq }, stroke)
		end
		return ring
	end
	-- Harte Kanten im Verlauf schneiden Bögen mit klaren Enden aus dem Kreis.
	-- Gedreht wird der Ring selbst: ein gedrehter Verlauf würde die Bögen je nach Winkel kürzen.
	local function arcSeq(k, twin)
		if twin then
			return nseq({ { 0, 0 }, { k, 0 }, { k + 0.002, 1 }, { 0.998 - k, 1 }, { 1 - k, 0 }, { 1, 0 } })
		end
		return nseq({ { 0, 0 }, { k, 0 }, { k + 0.002, 1 }, { 1, 1 } })
	end

	strokeRing(472, 1, 0.84, nil) -- äußere Haarlinie
	strokeRing(372, 1, 0.7, nil) -- Rand der Kernscheibe
	local arcScan = strokeRing(472, 3, 0.05, arcSeq(0.012)) -- kurzer, schneller Scanner auf der Haarlinie
	local arcA = strokeRing(440, 2, 0.15, arcSeq(0.12, true)) -- zwei gegenüberliegende Bögen
	local arcB = strokeRing(412, 1, 0.4, arcSeq(0.33)) -- ein langer Bogen

	local dashRing = frame({ BackgroundTransparency = 1, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(396, 396), ZIndex = 3 }, ringHolder)
	for i = 0, 39 do
		local a = i / 40 * TAU
		local dash = frame({
			AnchorPoint = CENTER,
			Position = UDim2.new(0.5, math.cos(a) * 198, 0.5, math.sin(a) * 198),
			Size = UDim2.fromOffset(12, 2),
			Rotation = math.deg(a) + 90,
			ZIndex = 3,
		}, dashRing)
		fadeIn("rings", dash, "BackgroundTransparency", if i % 10 == 0 then 0.1 else 0.55)
	end

	local tickRing = frame({ BackgroundTransparency = 1, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(540, 540), ZIndex = 3 }, ringHolder)
	for i = 0, 119 do
		local a = i / 120 * TAU
		local len, thick, target = 4, 1, 0.72
		if i % 30 == 0 then
			len, thick, target = 18, 2, 0
		elseif i % 10 == 0 then
			len, target = 12, 0.2
		elseif i % 5 == 0 then
			len, target = 8, 0.45
		end
		local r = 246 + len / 2
		local tick = frame({
			AnchorPoint = CENTER,
			Position = UDim2.new(0.5, math.cos(a) * r, 0.5, math.sin(a) * r),
			Size = UDim2.fromOffset(len, thick),
			Rotation = math.deg(a),
			ZIndex = 3,
		}, tickRing)
		fadeIn("rings", tick, "BackgroundTransparency", target)
	end

	---------------------------------------------------------------- Unendlich-Zeichen (Lemniskate als durchgehende Neon-Linie)
	local LEM_A = 165
	local SEGMENTS = 180
	local TRAIL = 1.9 -- Schweiflänge der Kometen, im Kurvenparameter gemessen
	local DRAW_TIME = 1.1 -- so lange zeichnet sich das Zeichen im Intro selbst

	local symbol = frame({
		Name = "Infinity",
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0.5, SYMBOL_Y),
		Size = UDim2.fromOffset(LEM_A * 2, 130),
		ZIndex = 4,
	}, stage)
	local symbolScale = new("UIScale", {}, symbol)

	-- Die Kurve besteht aus kurzen, gedrehten Strichen: ein weicher Schein und darüber eine feine Linie
	local function segmentPiece(x0, y0, x1, y1, height, z)
		return frame({
			AnchorPoint = CENTER,
			Position = UDim2.new(0.5, (x0 + x1) / 2, 0.5, (y0 + y1) / 2),
			Size = UDim2.fromOffset(math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2), height),
			Rotation = math.deg(math.atan2(y1 - y0, x1 - x0)),
			BackgroundTransparency = 1,
			ZIndex = z,
		}, symbol)
	end
	local segments = {}
	for i = 1, SEGMENTS do
		local u0, u1 = (i - 1) / SEGMENTS * TAU, i / SEGMENTS * TAU
		local x0, y0 = lemniscate(u0, LEM_A)
		local x1, y1 = lemniscate(u1, LEM_A)
		segments[i] = {
			u = (u0 + u1) / 2,
			len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2),
			glow = segmentPiece(x0, y0, x1, y1, 9, 1),
			line = segmentPiece(x0, y0, x1, y1, 2, 2),
			shown = 0,
		}
	end

	-- Kometenköpfe: heller Kern, Lichthof und ein feiner Lichtstern
	local heads = {}
	for c = 1, 2 do
		local head = { glint = {} }
		head.halo = frame({ AnchorPoint = CENTER, Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1, ZIndex = 3 }, symbol)
		round(head.halo)
		head.core = frame({ AnchorPoint = CENTER, Size = UDim2.fromOffset(7, 7), BackgroundTransparency = 1, ZIndex = 4 }, symbol)
		round(head.core)
		for k = 1, 2 do
			local bar = frame({ AnchorPoint = CENTER, Size = UDim2.fromOffset(46, 1), Rotation = k * 90, BackgroundTransparency = 1, ZIndex = 4 }, symbol)
			new("UIGradient", { Transparency = nseq({ { 0, 1 }, { 0.5, 0 }, { 1, 1 } }) }, bar)
			head.glint[k] = bar
		end
		heads[c] = head
	end

	-- Kleiner Diamant im Kreuzungspunkt
	local gem = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(6, 6), Rotation = 45, ZIndex = 4 }, symbol)
	fadeIn("rings", gem, "BackgroundTransparency", 0.1)

	---------------------------------------------------------------- Titel "INFINITY"
	local boundsParams = Instance.new("GetTextBoundsParams")
	local function measureWidth(text, font, size)
		boundsParams.Text = text
		boundsParams.Font = font
		boundsParams.Size = size
		boundsParams.Width = math.huge
		local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, boundsParams)
		return if ok then math.ceil(bounds.X) else math.ceil(size * 0.9)
	end

	local letters = {}
	local cursorX = 0
	for i = 1, #TITLE do
		local char = TITLE:sub(i, i)
		local w = measureWidth(char, TITLE_FONT, TITLE_SIZE)
		letters[i] = { char = char, x = cursorX, w = w }
		cursorX += w + TRACKING
	end
	local ROW_WIDTH = cursorX - TRACKING
	local ROW_HEIGHT = 130

	local titleHolder = frame({
		Name = "Title",
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0.5, TITLE_Y),
		Size = UDim2.fromOffset(ROW_WIDTH, ROW_HEIGHT),
		ZIndex = 4,
	}, stage)
	local titleFit = new("UIScale", {}, titleHolder) -- verkleinert den Titel auf schmalen Bildschirmen

	local function letterHome(L)
		return UDim2.new(0, L.x + L.w / 2, 0.5, 0)
	end

	local function makeRow(name, z, color)
		local row = frame({ Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = z }, titleHolder)
		local labels = {}
		for i, L in letters do
			labels[i] = label({
				AnchorPoint = CENTER,
				Position = letterHome(L),
				Size = UDim2.fromOffset(L.w, ROW_HEIGHT),
				FontFace = TITLE_FONT,
				TextSize = TITLE_SIZE,
				Text = L.char,
				TextColor3 = color,
				TextTransparency = 1,
				ZIndex = z,
			}, row)
		end
		return row, labels
	end

	-- Zwei "Geister"-Kopien für den Glitch, dahinter die echte Zeile
	local ghostA, ghostALabels = makeRow("GhostA", 1, Color3.fromRGB(150, 150, 150))
	local ghostB, ghostBLabels = makeRow("GhostB", 2, WHITE)
	local mainRow, mainLabels = makeRow("Main", 3, WHITE)

	local letterFx = {}
	for i, lbl in mainLabels do
		local L = letters[i]
		local b = math.min(0.45, 36 / L.w) -- Glanzstreifen ~72 px breit, egal wie breit der Buchstabe ist
		letterFx[i] = {
			scale = new("UIScale", {}, lbl),
			stroke = new("UIStroke", { Color = WHITE, Thickness = 2, Transparency = 1, LineJoinMode = Enum.LineJoinMode.Round }, lbl),
			gradient = new("UIGradient", {
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, SHADE),
					ColorSequenceKeypoint.new(0.5 - b, SHADE),
					ColorSequenceKeypoint.new(0.5, WHITE),
					ColorSequenceKeypoint.new(0.5 + b, SHADE),
					ColorSequenceKeypoint.new(1, SHADE),
				}),
				Offset = Vector2.new(-2, 0),
			}, lbl),
		}
	end

	-- Schwarze Streifen, die beim Glitch durch den Titel "reißen"
	local slices = {}
	for i = 1, 2 do
		slices[i] = frame({ BackgroundColor3 = BLACK, Size = UDim2.new(1, 40, 0, 4), Position = UDim2.fromOffset(-20, 0), Visible = false, ZIndex = 5 }, titleHolder)
	end

	-- Einschalt-Linie und Schockwelle
	local powerLine = frame({ AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0.5, SYMBOL_Y), Size = UDim2.fromOffset(0, 2), ZIndex = 10 }, stage)

	local shock = frame({
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0.5, SYMBOL_Y),
		Size = UDim2.fromOffset(40, 40),
		BackgroundTransparency = 1,
		ZIndex = 9,
	}, stage)
	round(shock)
	local shockStroke = new("UIStroke", { Color = WHITE, Thickness = 3, Transparency = 1 }, shock)

	---------------------------------------------------------------- Scanlines (über allem)
	local scanLayer = frame({ Name = "Scanlines", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4 }, fxGui)
	for i = 0, 119 do
		frame({
			BackgroundColor3 = BLACK,
			BackgroundTransparency = 0.9, -- dezent, damit das Emblem nicht gestreift wirkt
			Position = UDim2.fromScale(0, i / 120),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 4,
		}, scanLayer)
	end

	---------------------------------------------------------------- HUD (sicherer Bereich)
	local hud, hudScale = scaledRoot(hudGui, 1)
	local MARGIN = 28

	local function cornerText(ax, ay, text)
		local lbl = label({
			AnchorPoint = Vector2.new(ax, ay),
			Position = UDim2.new(ax, if ax == 0 then MARGIN else -MARGIN, ay, if ay == 0 then MARGIN + 46 else -MARGIN - 46),
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			FontFace = MONO_FONT,
			TextSize = 20,
			Text = text,
			TextXAlignment = if ax == 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
		}, hud)
		fadeIn("hud", lbl, "TextTransparency", 0.5)
		return lbl
	end
	cornerText(0, 1, "v333")

	-- Fortschrittsbalken unten in der Mitte
	local progressGroup = frame({
		Name = "Progress",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -64),
		Size = UDim2.fromOffset(560, 40),
	}, hud)

	local statusLabel = label({
		Size = UDim2.new(1, -100, 0, 24),
		FontFace = MONO_FONT,
		TextSize = 20,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, progressGroup)
	fadeIn("hud", statusLabel, "TextTransparency", 0.2)

	local percentLabel = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(100, 24),
		FontFace = MONO_BOLD,
		TextSize = 20,
		Text = "000%",
		TextXAlignment = Enum.TextXAlignment.Right,
	}, progressGroup)
	fadeIn("hud", percentLabel, "TextTransparency", 0)

	local track = frame({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 2) }, progressGroup)
	fadeIn("hud", track, "BackgroundTransparency", 0.85)
	local fill = frame({ Size = UDim2.fromScale(0, 1) }, track)
	fadeIn("hud", fill, "BackgroundTransparency", 0)
	local headStreak = frame({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(70, 4) }, fill)
	new("UIGradient", { Transparency = nseq({ { 0, 1 }, { 1, 0 } }) }, headStreak)
	fadeIn("hud", headStreak, "BackgroundTransparency", 0)
	local headDot = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(6, 6) }, fill)
	round(headDot)
	fadeIn("hud", headDot, "BackgroundTransparency", 0)

	---------------------------------------------------------------- Übergang: Vorhang, der sich am Ende teilt
	local shutterTop = frame({ BackgroundColor3 = BLACK, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0.5, 1) }, outroGui)
	local shutterBottom = frame({ BackgroundColor3 = BLACK, BackgroundTransparency = 1, Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0.5, 1) }, outroGui)
	local seam = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 0, 0, 2), BackgroundTransparency = 1, ZIndex = 2 }, outroGui)

	---------------------------------------------------------------- Responsives Layout
	local function relayout()
		local view = camera.ViewportSize
		if view.X < 1 or view.Y < 1 then
			view = Vector2.new(1920, 1080)
		end
		-- Untergrenze 0.6: kleinster Text (20 px) bleibt so mindestens 12 px groß.
		local s = math.clamp(math.min(view.X / 1920, view.Y / 1080), 0.6, 1.5)
		for _, pair in { { stage, stageScale }, { hud, hudScale } } do
			pair[1].Size = UDim2.fromScale(1 / s, 1 / s)
			pair[2].Scale = s
		end
		titleFit.Scale = math.min(1, (view.X / s - 80) / ROW_WIDTH)
	end
	relayout()
	local resizeConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(relayout)

	---------------------------------------------------------------- Animation pro Frame
	local state = {
		starAlpha = 0,
		starTarget = 0,
		warp = 1,
		warpTarget = 1,
		loopSpeed = 1.6,
		loopSpeedTarget = 1.6,
		cometAlpha = 0,
		cometTarget = 0,
		progress = 0,
		progressTarget = 0,
		titleShown = false,
		hudOn = false,
		trackAlpha = 0,
		trackTarget = 0,
		radarAlpha = 0,
		radarTarget = 0,
		radarSpeed = 90, -- Grad pro Sekunde
		radarSpeedTarget = 90,
	}
	local startClock = os.clock()
	local loopT, shimmerX, radarAngle = 0, -300, 300 -- Radar: 0 Grad = oben
	local drawProgress = -1 -- -1 = noch nicht gestartet, dann 0 bis 1, solange das Zeichen gezeichnet wird
	local pingAge = math.huge
	local statusIndex, statusTyped = 1, 0

	local function updateStars(t, dt)
		local half = starLayer.AbsoluteSize / 2
		local reach = half.Magnitude
		local px = stageScale.Scale
		local cy = half.Y + SYMBOL_Y * px -- Mitte des Emblems auf dem Bildschirm
		local beam = math.rad(radarAngle - 90)
		local sweepOn = state.radarAlpha > 0.01
		for _, star in stars do
			local f = star.frame
			local dir = Vector2.new(math.cos(star.angle), math.sin(star.angle))
			if REDUCED then
				-- Nur Funkeln, keine Bewegung
				local p = half + dir * star.dist * reach
				f.Position = UDim2.fromOffset(p.X, p.Y)
				f.Size = UDim2.fromOffset(2, 2)
				f.BackgroundTransparency = 1 - (0.5 + 0.5 * math.sin(t * star.speed * 6 + star.angle * 3)) * 0.6 * state.starAlpha
			else
				star.dist += star.speed * dt * (0.25 + star.dist * 1.6) * state.warp
				if star.dist > 1 then
					resetStar(star, false)
				end
				local d = star.dist
				local p = half + dir * d * reach
				f.Position = UDim2.fromOffset(p.X, p.Y)
				f.Size = UDim2.fromOffset(math.max(2, d * d * 46 * state.warp * px), if d > 0.5 then 2 else 1)
				f.Rotation = math.deg(star.angle)
				-- Der Radar-Strahl lässt Sterne kurz aufleuchten
				local opacity = math.clamp(d * 1.5, 0.05, 0.9)
				if sweepOn then
					local behind = (beam - math.atan2(p.Y - cy, p.X - half.X)) % TAU
					if behind < RADAR_SWEEP then
						opacity = math.min(1, opacity + 0.75 * state.radarAlpha * (1 - behind / RADAR_SWEEP) ^ 2)
					end
				end
				f.BackgroundTransparency = 1 - opacity * state.starAlpha
			end
		end
	end

	local function updateSymbol(dt)
		if drawProgress < 0 then
			return
		end
		if drawProgress < 1 then
			-- Der erste Komet ist die Zeichenspitze und läuft danach nahtlos weiter
			drawProgress = math.min(1, drawProgress + dt / DRAW_TIME)
			loopT = drawProgress * TAU
			if drawProgress >= 1 then
				state.loopSpeed = TAU / DRAW_TIME
			end
		else
			loopT += dt * state.loopSpeed
		end
		local drawn = drawProgress * SEGMENTS
		local comet, base = state.cometAlpha, state.trackAlpha
		for i, seg in segments do
			local boost = 0
			if comet > 0.002 then
				for c = 0, 1 do
					local behind = (loopT + c * math.pi - seg.u) % TAU
					if behind < TRAIL then
						boost = math.max(boost, (1 - behind / TRAIL) ^ 2)
					end
				end
				boost *= comet
			end
			local reveal = math.clamp(drawn - i + 1, 0, 1)
			local line = math.min(1, 0.38 * base + 0.62 * boost) * reveal
			-- Nur schreiben, wenn sich sichtbar etwas ändert
			if math.abs(line - seg.shown) > 0.003 then
				seg.shown = line
				seg.line.BackgroundTransparency = 1 - line
				seg.line.Size = UDim2.fromOffset(seg.len, 2 + 1.5 * boost)
				seg.glow.BackgroundTransparency = 1 - (0.05 * base + 0.2 * boost) * reveal
			end
		end
		for c, head in heads do
			local vis = comet
			if drawProgress < 1 then
				vis *= math.clamp((loopT - (c - 1) * math.pi) / 0.6, 0, 1)
			end
			local x, y = lemniscate(loopT + (c - 1) * math.pi, LEM_A)
			local pos = UDim2.new(0.5, x, 0.5, y)
			head.halo.Position = pos
			head.core.Position = pos
			head.halo.BackgroundTransparency = 1 - 0.16 * vis
			head.core.BackgroundTransparency = 1 - vis
			for _, bar in head.glint do
				bar.Position = pos
				bar.BackgroundTransparency = 1 - 0.8 * vis
			end
		end
	end

	local function updateRadar(dt)
		local a = state.radarAlpha
		local before = radarAngle
		radarAngle = (radarAngle + dt * state.radarSpeed) % 360
		radar.Rotation = radarAngle - 90
		if radarAngle < before and a > 0.3 then
			pingAge = 0 -- jede volle Umdrehung schickt oben eine Welle los
		end
		for _, part in radarParts do
			part.inst.BackgroundTransparency = 1 - part.opacity * a
		end
		pingAge += dt
		for k, ping in pings do
			local f = math.clamp((pingAge - (k - 1) * 0.14) / PING_TIME, 0, 1)
			local d = 372 + (1 - (1 - f) ^ 3) * 2300
			ping.ring.Size = UDim2.fromOffset(d, d)
			ping.stroke.Transparency = 1 - (1 - f) ^ 1.5 * 0.55 * a
		end
	end

	local function updateHud(t, dt)
		fill.Size = UDim2.fromScale(state.progress, 1)
		percentLabel.Text = string.format("%03d%%", math.floor(state.progress * 100 + 0.5))

		local step = statusIndex
		while STATUS_STEPS[step + 1] and state.progress >= STATUS_STEPS[step + 1].at - 0.001 do
			step += 1
		end
		if step ~= statusIndex then
			statusIndex, statusTyped = step, 0
		end
		statusTyped += dt * 38
		local text = STATUS_STEPS[statusIndex].text
		local cursor = if math.floor(t * 2.5) % 2 == 0 then "_" else " "
		statusLabel.Text = text:sub(1, math.floor(statusTyped)) .. cursor
	end

	local function update(dt)
		local t = os.clock() - startClock
		state.starAlpha = approach(state.starAlpha, state.starTarget, 3, dt)
		state.warp = approach(state.warp, state.warpTarget, 2.5, dt)
		state.loopSpeed = approach(state.loopSpeed, state.loopSpeedTarget, 2, dt)
		state.cometAlpha = approach(state.cometAlpha, state.cometTarget, 4, dt)
		state.progress = approach(state.progress, state.progressTarget, 7, dt)
		state.trackAlpha = approach(state.trackAlpha, state.trackTarget, 5, dt)
		state.radarAlpha = approach(state.radarAlpha, state.radarTarget, 2.5, dt)
		state.radarSpeed = approach(state.radarSpeed, state.radarSpeedTarget, 1.2, dt)

		updateStars(t, dt)
		updateSymbol(dt)

		if not REDUCED then
			arcScan.Rotation = (t * 150) % 360
			arcA.Rotation = (t * 32) % 360
			arcB.Rotation = (-t * 55) % 360
			dashRing.Rotation = (t * 14) % 360
			tickRing.Rotation = (-t * 5) % 360
			updateRadar(dt)
			-- Die Korona atmet und flackert kurz auf, wenn eine Radar-Welle startet
			glowScale.Scale = 1 + 0.03 * math.sin(t * 2.2) + 0.09 * (1 - math.clamp(pingAge / 0.6, 0, 1)) ^ 2

			if state.titleShown then
				-- Glanz, der über alle Buchstaben gleichzeitig läuft
				shimmerX += dt * 560
				if shimmerX > ROW_WIDTH + 900 then
					shimmerX = -300
				end
				for i, L in letters do
					letterFx[i].gradient.Offset = Vector2.new((shimmerX - L.x) / L.w - 0.5, 0)
				end
			end
		end

		if state.hudOn then
			updateHud(t, dt)
		end
	end

	local renderConn = RunService.RenderStepped:Connect(update)

	---------------------------------------------------------------- Glitch
	local alive = true

	local function setGhosts(transparency)
		for i = 1, #letters do
			ghostALabels[i].TextTransparency = transparency
			ghostBLabels[i].TextTransparency = transparency
		end
	end

	local function glitchBurst()
		for _ = 1, 3 do
			local dx = math.random(3, 9)
			ghostA.Position = UDim2.fromOffset(-dx, math.random(-2, 2))
			ghostB.Position = UDim2.fromOffset(dx, math.random(-2, 2))
			mainRow.Position = UDim2.fromOffset(math.random(-3, 3), 0)
			setGhosts(0.55)
			for _, slice in slices do
				slice.Position = UDim2.fromOffset(-20, math.random(10, ROW_HEIGHT - 14))
				slice.Size = UDim2.new(1, 40, 0, math.random(2, 7))
				slice.Visible = true
			end
			local swap = math.random(1, #letters)
			mainLabels[swap].Text = randomGlyph()
			task.wait(0.045)
			mainLabels[swap].Text = letters[swap].char
		end
		setGhosts(1)
		for _, slice in slices do
			slice.Visible = false
		end
		ghostA.Position = UDim2.new()
		ghostB.Position = UDim2.new()
		mainRow.Position = UDim2.new()
	end

	task.spawn(function()
		while alive do
			task.wait(1.4 + math.random() * 2.2)
			if alive and state.titleShown and not REDUCED then
				glitchBurst()
			end
		end
	end)

	-- Buchstabe erscheint: kurz zufällige Zeichen, dann rastet er mit einem Pop ein
	local function revealLetter(i)
		local lbl, fx = mainLabels[i], letterFx[i]
		local home = letterHome(letters[i])
		if not REDUCED then
			fx.scale.Scale = 1.35
			lbl.Position = home + UDim2.fromOffset(0, -22)
		end
		tween(lbl, "fast", { TextTransparency = 0 })
		tween(fx.stroke, "fast", { Transparency = 0.84 })
		if not REDUCED then
			local stopAt = os.clock() + 0.3
			while os.clock() < stopAt do
				lbl.Text = randomGlyph()
				task.wait(0.04)
			end
		end
		lbl.Text = letters[i].char
		tween(fx.scale, "pop", { Scale = 1 })
		tween(lbl, "pop", { Position = home })
	end

	---------------------------------------------------------------- Ablauf: Intro
	if not REDUCED then
		waitTween(tween(powerLine, "reveal", { Size = UDim2.fromOffset(760, 2) }))
		tween(powerLine, "enter", { Size = UDim2.fromOffset(760, 0), BackgroundTransparency = 1 })
	else
		powerLine.Visible = false
	end

	state.starTarget = 1
	showGroup("rings", "reveal")
	tween(ringScale, "reveal", { Scale = 1 })
	task.wait(0.25)

	-- Das Zeichen zeichnet sich selbst, die Zeichenspitze wird zum ersten Kometen
	state.trackTarget = if REDUCED then 1.8 else 1 -- ohne Kometen leuchtet die Linie heller
	drawProgress = if REDUCED then 1 else 0
	if not REDUCED then
		state.cometTarget = 1
	end
	task.wait(0.65)

	for i = 1, #letters do
		task.delay(if REDUCED then 0 else (i - 1) * 0.05, revealLetter, i)
	end
	task.wait(0.75)
	state.titleShown = true

	showGroup("hud", "reveal")
	state.hudOn = true
	if not REDUCED then
		state.radarTarget = 1
	end

	---------------------------------------------------------------- Ablauf: simuliertes Laden
	local STEPS = 12
	local weights, total = {}, 0
	for i = 1, STEPS do
		weights[i] = 0.4 + math.random()
		total += weights[i]
	end
	local acc = 0
	for i = 1, STEPS do
		task.wait(LOAD_TIME / STEPS * (0.5 + math.random()))
		acc += weights[i] / total
		state.progressTarget = if i == STEPS then 1 else acc
	end
	while state.progress < 0.999 do
		task.wait()
	end
	task.wait(0.5)

	---------------------------------------------------------------- Ablauf: Outro
	state.titleShown = false
	state.loopSpeedTarget = 11
	state.warpTarget = 7

	if not REDUCED then
		shockStroke.Transparency = 0
		tween(shock, "shock", { Size = UDim2.fromOffset(1500, 1500) })
		tween(shockStroke, "shock", { Transparency = 1 })
		tween(ringScale, "outro", { Scale = 1.25 })
		tween(symbolScale, "outro", { Scale = 0 })
	end
	state.cometTarget = 0
	state.trackTarget = 0
	state.radarTarget = 0
	state.radarSpeedTarget = 900 -- der Strahl dreht zum Abschied hoch

	for i, lbl in mainLabels do
		local L = letters[i]
		local goals = { TextTransparency = 1 }
		if not REDUCED then
			goals.Position = letterHome(L) + UDim2.fromOffset((L.x + L.w / 2 - ROW_WIDTH / 2) * 0.35, 0)
		end
		tween(lbl, "outro", goals)
		tween(letterFx[i].stroke, "exit", { Transparency = 1 })
	end
	hideGroup("rings", "exit")
	hideGroup("hud", "exit")
	task.wait(0.35)

	-- Vorhang schließen, alles dahinter aufräumen
	tween(shutterTop, "enter", { BackgroundTransparency = 0 })
	waitTween(tween(shutterBottom, "enter", { BackgroundTransparency = 0 }))
	alive = false
	renderConn:Disconnect()
	resizeConn:Disconnect()
	fxGui:Destroy()
	hudGui:Destroy()

	-- Vorhang teilt sich und gibt das Spiel frei
	if REDUCED then
		tween(shutterTop, "reveal", { BackgroundTransparency = 1 })
		waitTween(tween(shutterBottom, "reveal", { BackgroundTransparency = 1 }))
	else
		seam.BackgroundTransparency = 0
		waitTween(tween(seam, "enter", { Size = UDim2.new(1, 0, 0, 2) }))
		tween(seam, "split", { Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1 })
		tween(shutterTop, "split", { Position = UDim2.new(0, 0, -0.5, -2) })
		waitTween(tween(shutterBottom, "split", { Position = UDim2.new(0, 0, 1, 2) }))
	end
	outroGui:Destroy()
end

---------------------------------------------------------------- Menü
local function openMenu()
	local GRAY = Color3.fromRGB(125, 125, 125)
	local BODY = Color3.fromRGB(11, 11, 11)
	local UI_FONT = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
	local TOP_H, SIDE_W, TAB_H, TAB_GAP, PROFILE_H, EDGE, PAGE_Y = 50, 200, 40, 6, 64, 10, 98
	local GLOW = { 0.07, 0.035, 0.015 }
	local RED = Color3.fromRGB(255, 64, 64)
	local ContextActionService = game:GetService("ContextActionService")

	-- Untergrenze der Skalierung: Text bleibt >= 12 px, Tabs auf Touch-Geräten >= 44 px hoch
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local MIN_SCALE = if touchOnly then 1.1 else 0.8

	-------------------------------------------------- Federn: weiche, jederzeit unterbrechbare Übergänge
	local active = {}
	local function spring(value, speed, apply, isMotion)
		return { value = value, target = value, speed = speed, apply = apply, motion = isMotion }
	end
	local function push(s, target, snap)
		s.target = target
		if snap or (REDUCED and s.motion) then
			s.value = target
			active[s] = nil
			s.apply(target)
		else
			active[s] = true
		end
	end
	local function kick(s, value) -- Startwert setzen (z. B. für einen Pop), das Ziel bleibt
		if not (REDUCED and s.motion) then
			s.value = value
			active[s] = true
		end
	end

	-------------------------------------------------- Fenster
	local gui = makeGui("InfinityMenu", Enum.ScreenInsets.CoreUISafeInsets, 900)
	local root, rootScale = scaledRoot(gui, 1)
	local noSelectionImage = frame({ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, nil)

	local window = frame({ Name = "Window", BackgroundTransparency = 1, Visible = false, Size = UDim2.fromOffset(MENU_SIZE.X, MENU_SIZE.Y) }, root)

	local glowParts = {}
	for k, pad in { 4, 12, 24 } do
		local g = frame({
			AnchorPoint = CENTER,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, pad * 2, 1, pad * 2),
			BackgroundTransparency = 1,
			ZIndex = 1,
		}, window)
		new("UICorner", { CornerRadius = UDim.new(0, 10 + pad) }, g)
		glowParts[k] = g
	end

	-- Eckklammern wie im Ladebildschirm; sie rasten beim Öffnen auf das Fenster ein
	local brackets = {}
	for _, c in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
		for _, size in { UDim2.fromOffset(14, 2), UDim2.fromOffset(2, 14) } do
			local b = frame({ AnchorPoint = Vector2.new(c[1], c[2]), Size = size, BackgroundTransparency = 1, ZIndex = 3 }, window)
			table.insert(brackets, { frame = b, x = c[1], y = c[2] })
		end
	end

	-- Die Maske öffnet sich beim Start wie ein alter Röhrenbildschirm
	local mask = frame({
		Name = "Mask",
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		ZIndex = 2,
	}, window)
	local body = frame({
		Name = "Body",
		BackgroundColor3 = BODY,
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(MENU_SIZE.X, MENU_SIZE.Y),
		Active = true,
	}, mask)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, body)
	new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, body)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(WHITE, Color3.fromRGB(150, 150, 150)) }, body)
	-- Schwarzer Schleier zum Ein- und Ausblenden bei "Bewegung reduzieren"
	local veil = frame({ Name = "Veil", BackgroundColor3 = BLACK, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 50 }, body)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, veil)

	local bootLine = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, 2), ZIndex = 3 }, window)
	-- Die weiße Linie teilt sich beim Aufklappen in zwei Kanten, die mit den Rändern des Menüs nach oben und unten wandern
	local edgeTop = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 2), BackgroundTransparency = 1, ZIndex = 3 }, window)
	local edgeBottom = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 2), BackgroundTransparency = 1, ZIndex = 3 }, window)
	local EDGE_ON = 0.1 -- Deckkraft der Linien, damit sie zum Rand und den Eckklammern des Menüs passen
	for _, line in { bootLine, edgeTop, edgeBottom } do
		round(line)
		new("UIGradient", { Transparency = nseq({ { 0, 1 }, { 0.08, 0 }, { 0.92, 0 }, { 1, 1 } }) }, line)
	end
	bootLine.BackgroundTransparency = EDGE_ON
	local function splitEdges(token, tweenFn)
		bootLine.BackgroundTransparency = 1
		edgeTop.Position = UDim2.fromScale(0.5, 0.5)
		edgeBottom.Position = UDim2.fromScale(0.5, 0.5)
		edgeTop.BackgroundTransparency = EDGE_ON
		edgeBottom.BackgroundTransparency = EDGE_ON
		tweenFn(edgeBottom, token, { Position = UDim2.fromScale(0.5, 1) })
		return tweenFn(edgeTop, token, { Position = UDim2.fromScale(0.5, 0) })
	end
	local function fadeEdges(tweenFn)
		tweenFn(edgeBottom, "enter", { BackgroundTransparency = 1 })
		tweenFn(edgeTop, "enter", { BackgroundTransparency = 1 })
	end

	-------------------------------------------------- Titelleiste (zum Verschieben)
	local topBar = frame({ Name = "TopBar", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, TOP_H), Active = true }, body)
	frame({ BackgroundTransparency = 0.92, Position = UDim2.fromOffset(0, TOP_H), Size = UDim2.new(1, 0, 0, 1) }, body)

	-- Schließen-Knopf oben rechts: wird beim Hovern und Drücken rot
	local closeButton = new("TextButton", {
		Name = "Close",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(40, 40),
		SelectionImageObject = noSelectionImage,
	}, topBar)
	local closeFace = frame({
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = RED,
		BackgroundTransparency = 1,
	}, closeButton)
	new("UICorner", { CornerRadius = UDim.new(0, 7) }, closeFace)
	local closeStroke = new("UIStroke", { Color = WHITE, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, closeFace)
	local closeScale = new("UIScale", {}, closeFace)
	local cross = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, closeFace)
	local crossBars = {}
	for k, rot in { 45, -45 } do
		crossBars[k] = frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(2, 14), Rotation = rot, BackgroundTransparency = 1 }, cross)
		round(crossBars[k])
	end

	local closeFx = {}
	local function paintClose()
		local h, p, a = closeFx.hover.value, closeFx.press.value, closeFx.alpha.value
		local m = if REDUCED then 0 else 1
		local red = math.max(h, p)
		for _, bar in crossBars do
			bar.BackgroundColor3 = Color3.fromRGB(170, 170, 170):Lerp(RED, red)
			bar.BackgroundTransparency = 1 - a
		end
		closeFace.BackgroundTransparency = 1 - (0.14 * h + 0.2 * p) * a
		closeStroke.Color = WHITE:Lerp(RED, red)
		closeStroke.Transparency = 1 - (0.1 + 0.5 * red) * a
		cross.Rotation = 90 * h * m -- dreht sich beim Hovern einmal (ein X sieht nach 90° gleich aus)
		closeScale.Scale = 1 - 0.08 * p * m
	end
	closeFx.hover = spring(0, 16, paintClose)
	closeFx.press = spring(0, 22, paintClose)
	closeFx.alpha = spring(0, 14, paintClose)

	-- Mini-Logo: Punkte auf einer Unendlich-Kurve, über die ein Komet läuft
	local LOGO_DOTS, LOGO_A = 26, 14
	local logo = frame({
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 20, 0.5, 0),
		Size = UDim2.fromOffset(LOGO_A * 2 + 4, 16),
	}, topBar)
	local logoDots = {}
	for k = 1, LOGO_DOTS do
		local x, y = lemniscate((k - 1) / LOGO_DOTS * math.pi * 2, LOGO_A)
		local d = frame({ AnchorPoint = CENTER, Position = UDim2.new(0.5, x, 0.5, y), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1 }, logo)
		round(d)
		logoDots[k] = d
	end

	local titleLabel = label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 20 + LOGO_A * 2 + 18, 0.5, 0),
		Size = UDim2.fromOffset(200, 24),
		FontFace = TITLE_FONT,
		TextSize = 17,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, topBar)

	local gripDots = {} -- Punkte oben rechts entfernt
	-- Unsichtbare Zugfläche über der Titelleiste, links neben dem X
	local dragArea = frame({ Name = "DragArea", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, -52, 1, 0), Active = true }, topBar)

	-------------------------------------------------- Seitenleiste
	local sidebar = frame({ Name = "Sidebar", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, TOP_H + 1), Size = UDim2.new(0, SIDE_W, 1, -(TOP_H + 1)) }, body)
	frame({ BackgroundTransparency = 0.92, Position = UDim2.fromOffset(SIDE_W, TOP_H + 1), Size = UDim2.new(0, 1, 1, -(TOP_H + 1)) }, body)

	local tabList = new("ScrollingFrame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 12),
		Size = UDim2.new(1, 0, 1, -(12 + PROFILE_H + 20)),
		CanvasSize = UDim2.fromOffset(0, #MENU_TABS * (TAB_H + TAB_GAP) - TAB_GAP),
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = WHITE,
		ScrollBarImageTransparency = 0.6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Selectable = false,
	}, sidebar)

	-- Markierung des aktiven Tabs: gleitet zum neuen Tab und streckt sich dabei
	local pill = frame({ Name = "Selection", AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1, ZIndex = 1 }, tabList)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, pill)
	new("UIGradient", { Transparency = nseq({ { 0, 0 }, { 1, 0.75 } }) }, pill)
	local accent = frame({ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), BackgroundTransparency = 1 }, pill)
	round(accent)

	-------------------------------------------------- Icons (aus UI-Formen gezeichnet, 18 x 18)
	local PILL = UDim.new(0.5, 0)
	local R2 = UDim.new(0, 2)

	local function paintParts(parts, color, alpha)
		for _, p in parts do
			if p.stroke then
				p.inst.Color = color
				p.inst.Transparency = 1 - (1 - p.base) * alpha
			else
				if not p.keepColor then
					p.inst.BackgroundColor3 = color
				end
				p.inst.BackgroundTransparency = 1 - (1 - p.base) * alpha
			end
		end
	end

	local function shape(parent, parts, x, y, w, h, opts)
		opts = opts or {}
		local f = frame({
			AnchorPoint = CENTER,
			Position = UDim2.new(0.5, x, 0.5, y),
			Size = UDim2.fromOffset(w, h),
			Rotation = opts.rot or 0,
			BackgroundTransparency = 1,
		}, parent)
		if opts.radius then
			new("UICorner", { CornerRadius = opts.radius }, f)
		end
		if opts.ring then
			local st = new("UIStroke", { Color = WHITE, Thickness = opts.ring, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
			table.insert(parts, { inst = st, stroke = true, base = opts.base or 0 })
			if opts.fill then
				f.BackgroundColor3 = opts.fill
				table.insert(parts, { inst = f, base = 0, keepColor = true })
			end
		else
			table.insert(parts, { inst = f, base = opts.base or 0 })
		end
		return f
	end

	local function group(parent)
		return frame({ AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, parent)
	end

	-- Jedes Icon gibt eine Funktion zurück, die es beim Hovern bewegt (v = 0 bis 1)
	local ICONS = {}

	function ICONS.Main(p, parts) -- Kacheln, die beim Hovern auseinandergehen
		local cells = {}
		for k, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
			local size = if k == 2 then 5 else 7
			cells[k] = { shape(p, parts, c[1] * 4.5, c[2] * 4.5, size, size, { radius = R2, ring = if k == 2 then 1.5 else nil }), c }
		end
		return function(v)
			local d = 4.5 + 1.2 * v
			for _, cell in cells do
				cell[1].Position = UDim2.new(0.5, cell[2][1] * d, 0.5, cell[2][2] * d)
			end
		end
	end

	function ICONS.Visuals(p, parts) -- Auge, das sich öffnet
		local lid = shape(p, parts, 0, 0, 15, 8, { radius = PILL, ring = 1.5 })
		local pupil = shape(p, parts, 0, 0, 5, 5, { radius = PILL })
		return function(v)
			lid.Size = UDim2.fromOffset(15, 8 + 2 * v)
			pupil.Size = UDim2.fromOffset(5 + 2 * v, 5 + 2 * v)
		end
	end

	function ICONS.Avatar(p, parts) -- Figur, deren Kopf leicht hochgeht
		local head = shape(p, parts, 0, -4, 7, 7, { radius = PILL })
		shape(p, parts, 0, 5.5, 14, 6, { radius = UDim.new(0, 3) })
		return function(v)
			head.Position = UDim2.new(0.5, 0, 0.5, -4 - 1.5 * v)
		end
	end

	function ICONS.Configs(p, parts) -- Schieberegler, deren Knöpfe wandern
		local knobs = {}
		for k, row in { { -5, -3, 3 }, { 0, 3, -3 }, { 5, -1, 2 } } do
			shape(p, parts, 0, row[1], 16, 2, { base = 0.45 })
			knobs[k] = { shape(p, parts, row[2], row[1], 4, 4, { radius = PILL, ring = 1.5, fill = BODY }), row }
		end
		return function(v)
			for _, knob in knobs do
				local row = knob[2]
				knob[1].Position = UDim2.new(0.5, row[2] + (row[3] - row[2]) * v, 0.5, row[1])
			end
		end
	end

	function ICONS.Settings(p, parts) -- Zahnrad, das sich dreht
		local spin = group(p)
		for k = 0, 7 do
			local a = k / 8 * math.pi * 2
			shape(spin, parts, math.cos(a) * 7, math.sin(a) * 7, 3, 4, { rot = math.deg(a) + 90 })
		end
		shape(spin, parts, 0, 0, 10, 10, { radius = PILL, ring = 2 })
		return function(v)
			spin.Rotation = 90 * v
		end
	end

	function ICONS.Credits(p, parts) -- Abzeichen, das sich dreht
		local spin = group(p)
		shape(spin, parts, 0, 0, 10, 10, { radius = R2, ring = 1.5 })
		shape(spin, parts, 0, 0, 10, 10, { radius = R2, ring = 1.5, rot = 45 })
		shape(p, parts, 0, 0, 3, 3, { radius = PILL })
		return function(v)
			spin.Rotation = 45 * v
		end
	end

	local function defaultIcon(p, parts)
		shape(p, parts, 0, 0, 6, 6, { radius = PILL })
		return function() end
	end

	-------------------------------------------------- Tabs
	local tabs = {}
	local selectTab -- weiter unten definiert

	local function isPointer(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end

	for i, name in MENU_TABS do
		local y = (i - 1) * (TAB_H + TAB_GAP)
		local button = new("TextButton", {
			Name = name,
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(10, y),
			Size = UDim2.new(1, -20, 0, TAB_H),
			SelectionImageObject = noSelectionImage,
			ZIndex = 2,
		}, tabList)
		new("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
		local content = frame({ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, button)
		local press = new("UIScale", {}, content)
		local icon = frame({ BackgroundTransparency = 1, AnchorPoint = CENTER, Position = UDim2.new(0, 24, 0.5, 0), Size = UDim2.fromOffset(18, 18) }, content)
		local iconScale = new("UIScale", {}, icon)
		local parts = {}
		local flair = (ICONS[name] or defaultIcon)(icon, parts)
		local text = label({
			AnchorPoint = Vector2.new(0, 0.5),
			Size = UDim2.new(1, -90, 0, 20),
			FontFace = UI_FONT,
			TextSize = 16,
			Text = name,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, content)
		local num = label({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(28, 20),
			FontFace = MONO_FONT,
			TextSize = 15,
			Text = string.format("%02d", i),
			TextXAlignment = Enum.TextXAlignment.Right,
		}, content)

		local tab = { button = button, y = y }
		local function paint()
			local h, s, a = tab.hover.value, tab.sel.value, tab.alpha.value
			local m = if REDUCED then 0 else 1 -- bei "Bewegung reduzieren" nur Farbe, keine Bewegung
			local bright = math.max(s, h * 0.75)
			local color = GRAY:Lerp(WHITE, bright)
			button.BackgroundTransparency = 1 - 0.045 * h * (1 - s) * a
			content.Position = UDim2.fromOffset(tab.slide.value, 0)
			press.Scale = tab.press.value
			text.TextColor3 = color
			text.TextTransparency = 1 - a
			text.Position = UDim2.new(0, 46 + (5 * h + 2 * s) * m, 0.5, 0)
			num.TextColor3 = color
			num.TextTransparency = 1 - a * (0.2 + 0.5 * bright)
			iconScale.Scale = (1 + 0.12 * h * m) * tab.pop.value
			paintParts(parts, color, a)
			flair(h * m)
		end
		tab.hover = spring(0, 16, paint)
		tab.sel = spring(0, 12, paint)
		tab.alpha = spring(0, 10, paint)
		tab.slide = spring(if REDUCED then 0 else -16, 12, paint, true)
		tab.pop = spring(1, 9, paint, true)
		tab.press = spring(1, 22, paint, true)
		paint()
		tabs[i] = tab

		button.MouseEnter:Connect(function()
			if UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then
				for _, other in tabs do -- nur ein Tab gleichzeitig im Hover
					push(other.hover, if other == tab then 1 else 0)
				end
			end
		end)
		button.MouseLeave:Connect(function()
			push(tab.hover, 0)
		end)
		button.SelectionGained:Connect(function()
			push(tab.hover, 1)
		end)
		button.SelectionLost:Connect(function()
			push(tab.hover, 0)
		end)
		button.InputBegan:Connect(function(input)
			if isPointer(input) then
				push(tab.press, 0.96)
			end
		end)
		button.InputEnded:Connect(function(input)
			if isPointer(input) then
				push(tab.press, 1)
			end
		end)
		button.Activated:Connect(function()
			selectTab(i)
		end)
	end
	tabList.MouseLeave:Connect(function()
		for _, tab in tabs do
			push(tab.hover, 0)
		end
	end)

	-------------------------------------------------- Inhaltsbereich (Seiten bleiben leer)
	local contentArea = frame({
		Name = "Content",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(SIDE_W + 1, TOP_H + 1),
		Size = UDim2.new(1, -(SIDE_W + 1), 1, -(TOP_H + 1)),
	}, body)
	local headerIndex = label({
		Position = UDim2.fromOffset(26, 18),
		Size = UDim2.fromOffset(120, 18),
		FontFace = MONO_FONT,
		TextSize = 15,
		Text = "",
		TextColor3 = GRAY,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, contentArea)
	local headerTitle = label({
		Position = UDim2.fromOffset(26, 40),
		Size = UDim2.new(1, -52, 0, 32),
		FontFace = TITLE_FONT,
		TextSize = 26,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, contentArea)
	local headerLine = frame({ BackgroundTransparency = 0.9, ClipsDescendants = true, Position = UDim2.fromOffset(26, 86), Size = UDim2.new(1, -52, 0, 1) }, contentArea)
	local sweep = frame({ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -90, 0.5, 0), Size = UDim2.fromOffset(90, 1) }, headerLine)
	new("UIGradient", { Transparency = nseq({ { 0, 1 }, { 0.7, 0 }, { 1, 1 } }) }, sweep)

	-- Eine leere Seite pro Tab: hier kommt später dein eigener Inhalt rein
	local pages, pageVersion = {}, {}
	for i, name in MENU_TABS do
		pages[i] = new("CanvasGroup", {
			Name = name,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			GroupTransparency = 1,
			Visible = false,
			Position = UDim2.fromOffset(0, PAGE_Y),
			Size = UDim2.new(1, 0, 1, -PAGE_Y),
		}, contentArea)
		pageVersion[i] = 0
	end

	-------------------------------------------------- Settings page
	local keyCapture = { active = false, cancel = nil }
	Hitbox.blocked = function()
		return keyCapture.active
	end
	local featureHotkeys = {}
	connectTracked(UserInputService.InputBegan, function(input, gameProcessed)
		if gameProcessed or keyCapture.active then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		local fn = featureHotkeys[input.KeyCode]
		if fn then
			fn()
		end
	end)
	local menuKeyValue
	local function keyDisplayName(key)
		return (key.Name:gsub("(%l)(%u)", "%1 %2"))
	end
	local startupHook
	local windowApi = {}
	local rebindKeys, relayoutRef -- assigned further below, once the menu functions exist

	local function refreshHud()
		if Hud then
			Hud.refresh()
		end
	end

	-- Smooth scrolling: eases mouse-wheel scrolling of the menu's scroll frames
	local smooth = { frames = {}, hovered = nil, targets = {}, easing = {}, on = false, wheel = nil, step = nil }

	local function isShown(inst)
		while inst and inst ~= gui do
			if inst:IsA("GuiObject") and not inst.Visible then
				return false
			end
			inst = inst.Parent
		end
		return gui.Enabled
	end

	local function smoothRegister(scrollFrame)
		table.insert(smooth.frames, scrollFrame)
		scrollFrame.MouseEnter:Connect(function()
			smooth.hovered = scrollFrame
		end)
		scrollFrame.MouseLeave:Connect(function()
			if smooth.hovered == scrollFrame then
				smooth.hovered = nil
			end
		end)
		if smooth.on then
			scrollFrame.ScrollingEnabled = false
		end
	end

	local function setSmoothScrolling(on)
		if on == smooth.on or (on and touchOnly) then
			return
		end
		smooth.on = on
		for _, scrollFrame in smooth.frames do
			scrollFrame.ScrollingEnabled = not on
		end
		if smooth.wheel then
			smooth.wheel:Disconnect()
			smooth.wheel = nil
		end
		if smooth.step then
			smooth.step:Disconnect()
			smooth.step = nil
		end
		table.clear(smooth.easing)
		if not on then
			return
		end
		smooth.wheel = connectTracked(UserInputService.InputChanged, function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseWheel then
				return
			end
			local target = smooth.hovered
			if not target or not isShown(target) then
				return
			end
			local maxY = math.max(0, target.AbsoluteCanvasSize.Y - target.AbsoluteWindowSize.Y)
			local base = if smooth.easing[target] then smooth.targets[target] else target.CanvasPosition.Y
			smooth.targets[target] = math.clamp(base - input.Position.Z * 72, 0, maxY)
			smooth.easing[target] = true
		end)
		smooth.step = connectTracked(RunService.RenderStepped, function(dt)
			for scrollFrame in smooth.easing do
				if not scrollFrame.Parent then
					smooth.easing[scrollFrame] = nil
					continue
				end
				local goal = smooth.targets[scrollFrame]
				local nextY = approach(scrollFrame.CanvasPosition.Y, goal, 16, dt)
				if math.abs(nextY - goal) < 0.5 then
					nextY = goal
					smooth.easing[scrollFrame] = nil
				end
				scrollFrame.CanvasPosition = Vector2.new(0, nextY)
			end
		end)
	end
	smoothRegister(tabList)

	local settingsIndex = table.find(MENU_TABS, "Settings")
	if settingsIndex then
		local OFF_TRACK = Color3.fromRGB(38, 38, 38)
		local KNOB_OFF = Color3.fromRGB(150, 150, 150)
		local PANEL = Color3.fromRGB(20, 20, 20)
		local settingControls = { toggles = {}, sliders = {}, keys = {}, colors = {} }
		local avatarApi = {}

		local scroll = new("ScrollingFrame", {
			Name = "Scroll",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = WHITE,
			ScrollBarImageTransparency = 0.6,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Selectable = false,
		}, pages[settingsIndex])
		new("UIPadding", {
			PaddingLeft = UDim.new(0, 26),
			PaddingRight = UDim.new(0, 26),
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 24),
		}, scroll)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 14) }, scroll)
		smoothRegister(scroll)

		local order = 0
		local function nextOrder()
			order += 1
			return order
		end

		local function fmt(value, decimals)
			local text = string.format("%." .. decimals .. "f", value)
			if decimals > 0 then
				text = (text:gsub("0+$", "")):gsub("%.$", "")
			end
			return text
		end

		-- A row is a CanvasGroup so a whole row can be dimmed when it is disabled
		local function makeRow(parent, height)
			local row = new("CanvasGroup", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, height),
				LayoutOrder = nextOrder(),
			}, parent)
			local api = { root = row, enabled = true }
			local dimS = spring(0, 14, function(v)
				row.GroupTransparency = 0.55 * v
			end)
			function api.setEnabled(on, snap)
				api.enabled = on
				push(dimS, if on then 0 else 1, snap)
			end
			return row, api
		end

		-- Collapsible section with a header line and a V-shaped chevron
		local function section(title, host)
			local box = frame({
				Name = title,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = nextOrder(),
			}, host or scroll)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, box)
			local header = new("TextButton", {
				Name = "Header",
				Text = "",
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 30),
				LayoutOrder = 0,
				SelectionImageObject = noSelectionImage,
			}, box)
			label({
				Size = UDim2.new(1, -30, 1, -4),
				FontFace = MONO_FONT,
				TextSize = 14,
				Text = string.upper(title),
				TextColor3 = GRAY,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, header)
			frame({
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.fromScale(0, 1),
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundTransparency = 0.9,
			}, header)
			local chevron = frame({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -4, 0.5, -2),
				Size = UDim2.fromOffset(14, 8),
				BackgroundTransparency = 1,
			}, header)
			for _, side in { { 0.28, 40 }, { 0.72, -40 } } do
				round(frame({
					AnchorPoint = CENTER,
					Position = UDim2.fromScale(side[1], 0.5),
					Size = UDim2.fromOffset(9, 2),
					Rotation = side[2],
					BackgroundColor3 = GRAY,
				}, chevron))
			end
			local content = frame({
				Name = "Content",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 1,
			}, box)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, content)
			header.Activated:Connect(function()
				content.Visible = not content.Visible
				tween(chevron, "fast", { Rotation = if content.Visible then 0 else -90 })
			end)
			return content
		end

		-- Toggle switch row. onChange(newValue) may return false to refuse the change.
		local function toggleRow(parent, text, onChange)
			local row, api = makeRow(parent, 36)
			label({
				Size = UDim2.new(1, -210, 1, 0),
				FontFace = UI_FONT,
				TextSize = 16,
				Text = text,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			local note = label({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -100, 0.5, 0),
				Size = UDim2.fromOffset(90, 16),
				FontFace = MONO_FONT,
				TextSize = 12,
				Text = "",
				TextColor3 = GRAY,
				TextXAlignment = Enum.TextXAlignment.Right,
			}, row)
			local button = new("TextButton", {
				Name = "Switch",
				Text = "",
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -3, 0.5, 0),
				Size = UDim2.fromOffset(46, 26),
				SelectionImageObject = noSelectionImage,
			}, row)
			local track = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = OFF_TRACK }, button)
			round(track)
			local trackStroke = new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, track)
			local knob = frame({ AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = KNOB_OFF }, track)
			round(knob)

			local switchS, hoverS
			local function paint()
				local v, h = switchS.value, hoverS.value
				track.BackgroundColor3 = OFF_TRACK:Lerp(WHITE, v)
				knob.Position = UDim2.new(0, 3 + v * 20, 0.5, 0)
				knob.BackgroundColor3 = KNOB_OFF:Lerp(BODY, v)
				trackStroke.Transparency = 0.84 - 0.3 * h
			end
			switchS = spring(0, 16, paint, true)
			hoverS = spring(0, 18, paint)
			paint()

			api.value = false
			api.supported = true
			function api.set(on, snap)
				api.value = on
				push(switchS, if on then 1 else 0, snap)
			end
			function api.setSupported(ok, reason)
				api.supported = ok
				note.Text = if ok then "" else (reason or "UNSUPPORTED")
				api.setEnabled(ok, true)
			end
			local function activate()
				if not api.enabled or not api.supported then
					return
				end
				local want = not api.value
				local accepted, reason = onChange(want)
				if accepted == false then
					note.Text = reason or "UNSUPPORTED"
					task.delay(2, function()
						if api.supported and note.Parent then
							note.Text = ""
						end
					end)
					return
				end
				api.set(want)
				Notify(text, want)
			end
			button.Activated:Connect(activate)
			button.MouseEnter:Connect(function()
				push(hoverS, 1)
			end)
			button.MouseLeave:Connect(function()
				push(hoverS, 0)
			end)
			-- Per-feature hotkey: click, press a key to toggle this feature; Escape clears
			local keyBtn = new("TextButton", {
				Name = "Hotkey",
				Text = "+",
				AutoButtonColor = false,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -56, 0.5, 0),
				Size = UDim2.fromOffset(40, 22),
				BackgroundColor3 = PANEL,
				BorderSizePixel = 0,
				FontFace = MONO_FONT,
				TextSize = 12,
				TextColor3 = GRAY,
				SelectionImageObject = noSelectionImage,
			}, row)
			new("UICorner", { CornerRadius = UDim.new(0, 6) }, keyBtn)
			local keyBtnStroke = new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, keyBtn)
			local boundKey = nil
			local keyListener = nil
			local function paintKeyBtn()
				keyBtn.Text = if boundKey then boundKey.Name else "+"
				keyBtn.TextColor3 = if boundKey then WHITE else GRAY
			end
			local function stopCapture()
				keyCapture.active = false
				keyCapture.cancel = nil
				if keyListener then
					keyListener:Disconnect()
					keyListener = nil
				end
				keyBtnStroke.Transparency = 0.84
				paintKeyBtn()
			end
			local function bindKey(key)
				if boundKey then
					featureHotkeys[boundKey] = nil
				end
				boundKey = key
				if key then
					featureHotkeys[key] = activate
				end
				paintKeyBtn()
			end
			keyBtn.Activated:Connect(function()
				if keyCapture.cancel then
					keyCapture.cancel()
				end
				keyCapture.active = true
				keyCapture.cancel = stopCapture
				keyBtn.Text = "..."
				keyBtn.TextColor3 = WHITE
				keyBtnStroke.Transparency = 0.3
				keyListener = track(UserInputService.InputBegan:Connect(function(input)
					local kind = input.UserInputType
					if kind == Enum.UserInputType.Keyboard then
						local key = input.KeyCode
						if key == Enum.KeyCode.Escape then
							bindKey(nil)
							stopCapture()
						elseif key ~= Enum.KeyCode.Unknown then
							if key == Settings.menuKey or key == Settings.panicKey then
								keyBtn.Text = "USED"
								return
							end
							bindKey(key)
							stopCapture()
						end
					elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
						stopCapture()
					end
				end))
			end)
			settingControls.toggles[text] = { api = api, onChange = onChange }
			return api
		end

		-- One global drag handler shared by every slider
		local drag = nil
		connectTracked(UserInputService.InputChanged, function(input)
			if not drag then
				return
			end
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseMovement or (kind == Enum.UserInputType.Touch and input == drag.input) then
				drag.update(input.Position.X)
			end
		end)
		connectTracked(UserInputService.InputEnded, function(input)
			if drag and (input == drag.input or input.UserInputType == Enum.UserInputType.MouseButton1) then
				drag.finish()
				drag = nil
			end
		end)

		-- Slider row: label, editable value box and a track you can click or drag
		local function sliderRow(parent, text, cfg)
			local row, api = makeRow(parent, 58)
			label({
				Size = UDim2.new(1, -100, 0, 26),
				FontFace = UI_FONT,
				TextSize = 16,
				Text = text,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			local box = new("TextBox", {
				Name = "Value",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -3, 0, 1),
				Size = UDim2.fromOffset(76, 26),
				BackgroundColor3 = PANEL,
				BorderSizePixel = 0,
				ClearTextOnFocus = false,
				FontFace = MONO_FONT,
				TextSize = 14,
				TextColor3 = WHITE,
				Text = "",
				TextXAlignment = Enum.TextXAlignment.Center,
			}, row)
			new("UICorner", { CornerRadius = UDim.new(0, 6) }, box)
			local boxStroke = new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, box)
			local hit = new("TextButton", {
				Name = "Hit",
				Text = "",
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(0, 32),
				Size = UDim2.new(1, 0, 0, 22),
				SelectionImageObject = noSelectionImage,
			}, row)
			local track = frame({
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 8, 0.5, 0),
				Size = UDim2.new(1, -16, 0, 6),
				BackgroundColor3 = OFF_TRACK,
			}, hit)
			round(track)
			local fill = frame({ Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE }, track)
			round(fill)
			local knob = frame({
				AnchorPoint = CENTER,
				Position = UDim2.fromScale(0, 0.5),
				Size = UDim2.fromOffset(14, 14),
				BackgroundColor3 = WHITE,
				ZIndex = 2,
			}, track)
			round(knob)

			local function alphaOf(value)
				return math.clamp((value - cfg.min) / (cfg.max - cfg.min), 0, 1)
			end
			local slideS, hoverS
			local function paint()
				local a, h = slideS.value, hoverS.value
				fill.Size = UDim2.fromScale(a, 1)
				knob.Position = UDim2.fromScale(a, 0.5)
				local d = 14 + 3 * h
				knob.Size = UDim2.fromOffset(d, d)
			end
			slideS = spring(alphaOf(cfg.get()), 24, paint)
			hoverS = spring(0, 18, paint)
			paint()

			local function show(value)
				box.Text = fmt(value, cfg.decimals)
			end
			-- Clamp, snap to the step, apply and update every part of the row
			local function commit(value, snap)
				value = math.clamp(value, cfg.min, cfg.max)
				value = math.floor(value / cfg.step + 0.5) * cfg.step
				value = math.clamp(tonumber(string.format("%." .. cfg.decimals .. "f", value)) or cfg.min, cfg.min, cfg.max)
				cfg.set(value)
				show(value)
				push(slideS, alphaOf(value), snap)
			end
			show(cfg.get())

			function api.refresh()
				show(cfg.get())
				push(slideS, alphaOf(cfg.get()), true)
			end
			local baseSetEnabled = api.setEnabled
			function api.setEnabled(on, snap)
				baseSetEnabled(on, snap)
				box.TextEditable = on
			end

			local function alphaFromX(x)
				return math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
			end
			hit.InputBegan:Connect(function(input)
				if not api.enabled then
					return
				end
				local kind = input.UserInputType
				if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
					return
				end
				if drag then
					drag.finish()
				end
				local startX = input.Position.X
				local startAlpha = alphaFromX(startX)
				local width = math.max(1, track.AbsoluteSize.X) -- fixed while dragging, so a changing UI scale cannot feed back
				local scrollWas = scroll.ScrollingEnabled
				scroll.ScrollingEnabled = false
				push(hoverS, 1)
				commit(cfg.min + startAlpha * (cfg.max - cfg.min))
				drag = {
					input = input,
					update = function(x)
						local a = math.clamp(startAlpha + (x - startX) / width, 0, 1)
						commit(cfg.min + a * (cfg.max - cfg.min))
					end,
					finish = function()
						scroll.ScrollingEnabled = scrollWas
						push(hoverS, 0)
					end,
				}
			end)
			hit.MouseEnter:Connect(function()
				if api.enabled then
					push(hoverS, 1)
				end
			end)
			hit.MouseLeave:Connect(function()
				if not drag then
					push(hoverS, 0)
				end
			end)
			box.Focused:Connect(function()
				boxStroke.Transparency = 0.45
			end)
			box.FocusLost:Connect(function()
				boxStroke.Transparency = 0.84
				local typed = tonumber(box.Text)
				if typed then
					commit(typed)
				else
					show(cfg.get())
				end
			end)
			function api.commit(value)
				commit(value, true)
			end
			settingControls.sliders[text] = api
			return api
		end

		-- Key bind row: click, then press the new key (Escape cancels)
		local function keyRow(parent, text, getKey, setKey, otherKey)
			local row = makeRow(parent, 36)
			label({
				Size = UDim2.new(1, -130, 1, 0),
				FontFace = UI_FONT,
				TextSize = 16,
				Text = text,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			local button = new("TextButton", {
				Name = "Key",
				Text = getKey().Name,
				AutoButtonColor = false,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -3, 0.5, 0),
				Size = UDim2.fromOffset(112, 26),
				BackgroundColor3 = PANEL,
				BorderSizePixel = 0,
				FontFace = MONO_FONT,
				TextSize = 14,
				TextColor3 = WHITE,
				SelectionImageObject = noSelectionImage,
			}, row)
			new("UICorner", { CornerRadius = UDim.new(0, 6) }, button)
			local stroke = new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
			local listener = nil
			local function stop()
				keyCapture.active = false
				keyCapture.cancel = nil
				if listener then
					listener:Disconnect()
					listener = nil
				end
				button.Text = getKey().Name
				stroke.Transparency = 0.84
			end
			button.Activated:Connect(function()
				local wasWaiting = listener ~= nil
				if keyCapture.cancel then
					keyCapture.cancel() -- stops whichever key row is waiting, this one included
				end
				if wasWaiting then
					return
				end
				keyCapture.active = true
				keyCapture.cancel = stop
				button.Text = "PRESS KEY"
				stroke.Transparency = 0.3
				listener = track(UserInputService.InputBegan:Connect(function(input)
					local kind = input.UserInputType
					if kind == Enum.UserInputType.Keyboard then
						local key = input.KeyCode
						if key == Enum.KeyCode.Escape then
							stop()
						elseif key ~= Enum.KeyCode.Unknown then
							if key == otherKey() or key == Settings.hitboxKey then
								button.Text = "IN USE"
								return
							end
							setKey(key)
							stop()
							if rebindKeys then
								rebindKeys()
							end
						end
					elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
						stop()
					end
				end))
			end)
			settingControls.keys[text] = {
				refresh = function()
					button.Text = getKey().Name
				end,
			}
		end

		-- Color row: a small square shows the current color, a click opens a palette underneath (click again closes it).
		-- With host = an existing toggle row, the square sits inside that row instead of getting a row of its own.
		local function colorRow(parent, title, palette, get, set, host)
			local headRow, headApi
			if host then
				headRow, headApi = host.root, host
			else
				headRow, headApi = makeRow(parent, 36)
				label({
					Size = UDim2.new(1, -60, 1, 0),
					FontFace = UI_FONT,
					TextSize = 16,
					Text = title,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, headRow)
			end
			local square = new("TextButton", {
				Name = "ColorSquare",
				Text = "",
				AutoButtonColor = false,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = if host then UDim2.new(1, -56, 0.5, 0) else UDim2.new(1, -3, 0.5, 0),
				Size = UDim2.fromOffset(26, 26),
				BackgroundColor3 = get(),
				BorderSizePixel = 0,
				SelectionImageObject = noSelectionImage,
			}, headRow)
			new("UICorner", { CornerRadius = UDim.new(0, 6) }, square)
			local squareStroke = new("UIStroke", { Color = WHITE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, square)

			local panelRow, panelApi = makeRow(parent, 0)
			panelRow.AutomaticSize = Enum.AutomaticSize.Y
			panelRow.Visible = false
			local grid = frame({
				Name = "Grid",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 4),
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
			}, panelRow)
			new("UIGridLayout", {
				CellSize = UDim2.fromOffset(32, 32),
				CellPadding = UDim2.fromOffset(8, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}, grid)
			new("UIPadding", { PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3) }, grid)

			local strokes = {}
			local function refresh()
				square.BackgroundColor3 = get()
				for color, stroke in strokes do
					local on = color == get()
					stroke.Transparency = if on then 0 else 0.7
					stroke.Thickness = if on then 2 else 1
				end
			end
			local function setOpen(open)
				panelRow.Visible = open
				squareStroke.Transparency = if open then 0 else 0.6
			end
			for index, color in palette do
				local swatch = new("TextButton", {
					Text = "",
					AutoButtonColor = false,
					BackgroundColor3 = color,
					BorderSizePixel = 0,
					LayoutOrder = index,
					SelectionImageObject = noSelectionImage,
				}, grid)
				new("UICorner", { CornerRadius = UDim.new(0, 8) }, swatch)
				strokes[color] = new("UIStroke", { Color = WHITE, Transparency = 0.7, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, swatch)
				swatch.Activated:Connect(function()
					if headApi.enabled == false then
						return
					end
					set(color)
					refresh()
				end)
			end
			square.Activated:Connect(function()
				if headApi.enabled == false then
					return
				end
				setOpen(not panelRow.Visible)
			end)
			refresh()

			if not host then
				local baseSetEnabled = headApi.setEnabled
				function headApi.setEnabled(on, snap)
					baseSetEnabled(on, snap)
					panelApi.setEnabled(on, snap)
					if not on then
						setOpen(false)
					end
				end
			end
			headApi.refresh = refresh
			return headApi
		end

		-- Button with a second-click confirmation, so nothing happens by accident
		local function actionButton(parent, text, primary, confirmText, run)
			local button = new("TextButton", {
				Name = text,
				AutoButtonColor = false,
				Size = UDim2.new(1, 0, 0, 38),
				LayoutOrder = nextOrder(),
				BackgroundColor3 = if primary then WHITE else PANEL,
				BorderSizePixel = 0,
				FontFace = UI_FONT,
				TextSize = 16,
				TextColor3 = if primary then BODY else WHITE,
				Text = text,
				SelectionImageObject = noSelectionImage,
			}, parent)
			new("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
			local stroke = new("UIStroke", { Color = WHITE, Transparency = if primary then 1 else 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
			local hoverS
			hoverS = spring(0, 18, function(h)
				if primary then
					button.BackgroundColor3 = WHITE:Lerp(Color3.fromRGB(205, 205, 205), h)
				else
					button.BackgroundColor3 = PANEL:Lerp(Color3.fromRGB(34, 34, 34), h)
					stroke.Transparency = 0.84 - 0.25 * h
				end
			end)
			local armed, token = false, 0
			button.MouseEnter:Connect(function()
				push(hoverS, 1)
			end)
			button.MouseLeave:Connect(function()
				push(hoverS, 0)
			end)
			button.Activated:Connect(function()
				token += 1
				if armed then
					armed = false
					button.Text = text
					task.defer(run)
					return
				end
				armed = true
				button.Text = confirmText
				local mine = token
				task.delay(3, function()
					if armed and token == mine and button.Parent then
						armed = false
						button.Text = text
					end
				end)
			end)
		end

		---------------- Boxes (order of creation is the order inside the page)
		local camera = section("Camera")
		local performance = section("Performance")
		local interface = section("Interface")
		local overlays = section("Overlays")
		local keybinds = section("Keybinds")
		local session = section("Session")

		toggleRow(interface, "Smooth Scrolling", function(on)
			Settings.smoothScrolling = on
			setSmoothScrolling(on)
			refreshHud()
		end)

		local fovRow
		toggleRow(camera, "Custom FOV", function(on)
			Display.setCustomFov(on)
			fovRow.setEnabled(on)
			refreshHud()
		end)
		fovRow = sliderRow(camera, "FOV", {
			min = 30, max = 120, step = 1, decimals = 0,
			get = function() return Settings.fov end,
			set = function(v) Settings.fov = v end,
		})
		fovRow.setEnabled(false, true)

		local sensRow
		toggleRow(camera, "Camera Sensitivity", function(on)
			Settings.cameraSens = on
			if not Display.applySensitivity() then
				Settings.cameraSens = false
				Display.applySensitivity()
				return false
			end
			sensRow.setEnabled(on)
			refreshHud()
		end)
		sensRow = sliderRow(camera, "Sensitivity Multiplier", {
			min = 0.1, max = 3, step = 0.05, decimals = 2,
			get = function() return Settings.sensMult end,
			set = function(v)
				Settings.sensMult = v
				if Settings.cameraSens then
					Display.applySensitivity()
				end
			end,
		})
		sensRow.setEnabled(false, true)

		local stretchV, stretchH
		toggleRow(camera, "Stretch Res", function(on)
			Settings.stretchRes = on
			Display.refreshBinding()
			stretchV.setEnabled(on)
			stretchH.setEnabled(on)
			refreshHud()
		end)
		stretchV = sliderRow(camera, "Stretch Vertical", {
			min = 0.2, max = 1.5, step = 0.01, decimals = 2,
			get = function() return Settings.stretchV end,
			set = function(v) Settings.stretchV = v end,
		})
		stretchH = sliderRow(camera, "Stretch Horizontal", {
			min = 0.2, max = 2, step = 0.01, decimals = 2,
			get = function() return Settings.stretchH end,
			set = function(v) Settings.stretchH = v end,
		})
		stretchV.setEnabled(false, true)
		stretchH.setEnabled(false, true)

		local fpsRow = toggleRow(performance, "Unlock FPS", function(on)
			if not Display.setUnlockFps(on) then
				return false
			end
			Settings.unlockFps = on
			refreshHud()
		end)
		if not Display.fpsSupported() then
			fpsRow.setSupported(false, "NOT SUPPORTED")
		end

		toggleRow(performance, "Low Graphics", function(on)
			Display.setLowGraphics(on)
			Settings.lowGraphics = on
			refreshHud()
		end)

		keyRow(keybinds, "Menu bind", function() return Settings.menuKey end, function(k) Settings.menuKey = k end, function() return Settings.panicKey end)
		keyRow(keybinds, "Panic key", function() return Settings.panicKey end, function(k) Settings.panicKey = k end, function() return Settings.menuKey end)

		actionButton(session, "Rejoin", false, "CLICK AGAIN TO REJOIN", function()
			local ok = pcall(function()
				if #Players:GetPlayers() > 1 then
					TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
				else
					TeleportService:Teleport(game.PlaceId, player)
				end
			end)
			if not ok then
				pcall(function()
					TeleportService:Teleport(game.PlaceId, player)
				end)
			end
		end)
		actionButton(session, "Unload", true, "CLICK AGAIN TO UNLOAD", unloadAll)

		sliderRow(interface, "UI Scale", {
			min = 0.6, max = 1.6, step = 0.05, decimals = 2,
			get = function() return Settings.uiScale end,
			set = function(v)
				Settings.uiScale = v
				if relayoutRef then
					relayoutRef()
				end
			end,
		})
		sliderRow(interface, "UI Transparency", {
			min = 0, max = 0.6, step = 0.01, decimals = 2,
			get = function() return Settings.uiTransparency end,
			set = function(v)
				Settings.uiTransparency = v
				body.BackgroundTransparency = v
			end,
		})

		toggleRow(overlays, "Performance Stats", function(on)
			Settings.perfStats = on
			refreshHud()
		end)
		toggleRow(overlays, "Active Features", function(on)
			Settings.activeFeatures = on
			refreshHud()
		end)

		---------------------------------------------------------------- Configs page
		local configsIndex = table.find(MENU_TABS, "Configs")
		if configsIndex then
			local HttpService = game:GetService("HttpService")
			local DIR_ROOT, DIR_CONFIGS, AUTOLOAD_FILE = "Infinity", "Infinity/Configs", "Infinity/autoload.txt"
			local canStore = typeof(writefile) == "function"
				and typeof(readfile) == "function"
				and typeof(isfile) == "function"
				and typeof(isfolder) == "function"
				and typeof(makefolder) == "function"
				and typeof(listfiles) == "function"
			local canDelete = typeof(delfile) == "function"

			local TOGGLE_KEYS = {
				{ "Smooth Scrolling", "smoothScrolling" },
				{ "Custom FOV", "customFov" },
				{ "Camera Sensitivity", "cameraSens" },
				{ "Stretch Res", "stretchRes" },
				{ "Unlock FPS", "unlockFps" },
				{ "Low Graphics", "lowGraphics" },
				{ "Performance Stats", "perfStats" },
				{ "Active Features", "activeFeatures" },
				{ "Custom Skin Color", "customSkin" },
				{ "Rainbow Skin", "rainbowSkin" },
				{ "Headless", "headless" },
				{ "Korblox Right Leg", "korblox" },
				{ "Player ESP", "espPlayers" }, { "Boxes", "espBoxes" }, { "Skeleton", "espSkeleton" }, { "Names", "espNames" },
				{ "Health Bars", "espHealth" }, { "Distance", "espDistance" }, { "Tracers", "espTracers" }, { "Chams", "espChams" },
				{ "State Colors", "espStateColors" }, { "Boss ESP", "espBosses" }, { "Boss Alert", "bossAlert" },
				{ "Hit Numbers", "hitNumbers" },
				{ "Fullbright", "fullbright" }, { "Custom Time", "customTime" },
				{ "No Camera Shake", "noShake" }, { "No Hit Effects", "noHitFx" },
				{ "Player List", "playerList" }, { "Radar", "radar" },
				{ "Self Glow", "selfGlow" },
				{ "Hitbox", "hitbox" }, { "Hitbox Team Check", "hitboxTeamCheck" }, { "Hitbox Size Scaling", "hitboxScaling" },
				{ "Hitbox Smart Mode", "hitboxSmart" }, { "Show Hitbox Visuals", "hitboxVisuals" },
			}
			local SLIDER_KEYS = {
				{ "FOV", "fov" },
				{ "Sensitivity Multiplier", "sensMult" },
				{ "Stretch Vertical", "stretchV" },
				{ "Stretch Horizontal", "stretchH" },
				{ "UI Scale", "uiScale" },
				{ "UI Transparency", "uiTransparency" },
				{ "Rainbow Speed", "rainbowSpeed" },
				{ "ESP Distance", "espMaxDist" }, { "Time of Day", "timeOfDay" },
				{ "Cloud Cover", "cloudCover" },
				{ "Radar Size", "radarSize" }, { "Radar Range", "radarRange" },
				{ "Hitbox Size", "hitboxSize" }, { "Hitbox Transparency", "hitboxAlpha" },
			}

			local cfgScroll = new("ScrollingFrame", {
				Name = "Scroll",
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 2,
				ScrollBarImageColor3 = WHITE,
				ScrollBarImageTransparency = 0.6,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Selectable = false,
			}, pages[configsIndex])
			new("UIPadding", {
				PaddingLeft = UDim.new(0, 26),
				PaddingRight = UDim.new(0, 26),
				PaddingTop = UDim.new(0, 8),
				PaddingBottom = UDim.new(0, 24),
			}, cfgScroll)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 14) }, cfgScroll)
			smoothRegister(cfgScroll)

			local manage = section("Manage", cfgScroll)
			local listSection = section("Saved configs", cfgScroll)

			-------- state
			local selected, autoloadName = nil, nil
			local knownNames, nameSet = {}, {}
			local includeWindow = true

			-------- status line
			local statusLabel = label({
				Name = "Status",
				Size = UDim2.new(1, 0, 0, 18),
				FontFace = MONO_FONT,
				TextSize = 12,
				Text = if canStore then "" else "FILE ACCESS NOT SUPPORTED BY THIS EXECUTOR",
				TextColor3 = GRAY,
				TextXAlignment = Enum.TextXAlignment.Left,
				LayoutOrder = 1000000,
			}, manage)
			local statusToken = 0
			local function setStatus(text)
				statusToken += 1
				local mine = statusToken
				statusLabel.Text = string.upper(text)
				task.delay(4, function()
					if statusToken == mine and statusLabel.Parent then
						statusLabel.Text = ""
					end
				end)
			end

			-------- file layer
			local function cleanName(text)
				text = string.gsub(tostring(text or ""), "[^%w _%-]", "")
				text = string.match(text, "^%s*(.-)%s*$") or ""
				return string.sub(text, 1, 24)
			end

			local function ensureDirs()
				if not canStore then
					return false
				end
				pcall(function()
					if not isfolder(DIR_ROOT) then
						makefolder(DIR_ROOT)
					end
					if not isfolder(DIR_CONFIGS) then
						makefolder(DIR_CONFIGS)
					end
				end)
				local ok, present = pcall(isfolder, DIR_CONFIGS)
				return ok and present == true
			end

			local function pathOf(name)
				return DIR_CONFIGS .. "/" .. name .. ".json"
			end

			local function listConfigs()
				local names = {}
				if not canStore then
					return names
				end
				local ok, files = pcall(listfiles, DIR_CONFIGS)
				if ok and typeof(files) == "table" then
					for _, path in files do
						local name = string.match(tostring(path), "([^/\\]+)%.json$")
						if name and cleanName(name) == name then
							table.insert(names, name)
						end
					end
				end
				table.sort(names, function(a, b)
					return string.lower(a) < string.lower(b)
				end)
				return names
			end

			local function readAutoload()
				if not canStore then
					return nil
				end
				local ok, text = pcall(function()
					if isfile(AUTOLOAD_FILE) then
						return readfile(AUTOLOAD_FILE)
					end
					return nil
				end)
				if ok and typeof(text) == "string" then
					local name = cleanName(text)
					if name ~= "" then
						return name
					end
				end
				return nil
			end

			local function writeAutoload(name)
				if not ensureDirs() then
					return false
				end
				return (pcall(writefile, AUTOLOAD_FILE, name or ""))
			end

			-------- snapshot / apply
			local function snapshot()
				local data = { format = 1, settings = {}, keys = {} }
				for _, pair in TOGGLE_KEYS do
					data.settings[pair[2]] = Settings[pair[2]] == true
				end
				for _, pair in SLIDER_KEYS do
					data.settings[pair[2]] = Settings[pair[2]]
				end
				for _, key in { "skinColor", "selfColor", "hitboxColor" } do
					local c = Settings[key]
					data.settings[key] = string.format("%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
				end
				data.keys.menu = Settings.menuKey.Name
				data.keys.panic = Settings.panicKey.Name
				data.keys.hitbox = if Settings.hitboxKey then Settings.hitboxKey.Name else nil
				if includeWindow then
					local pos, size = windowApi.get()
					data.window = { x = pos.X, y = pos.Y, w = size.X, h = size.Y }
				end
				return data
			end

			local function isNumber(value)
				return typeof(value) == "number" and value == value and math.abs(value) < 1e6
			end

			local function keyFromName(name)
				if typeof(name) ~= "string" then
					return nil
				end
				local ok, key = pcall(function()
					return Enum.KeyCode[name]
				end)
				if ok and typeof(key) == "EnumItem" and key ~= Enum.KeyCode.Unknown and key ~= Enum.KeyCode.Escape then
					return key
				end
				return nil
			end

			local function applyData(data)
				if typeof(data) ~= "table" or typeof(data.settings) ~= "table" then
					return false
				end
				local values = data.settings
				for _, pair in SLIDER_KEYS do
					local control, value = settingControls.sliders[pair[1]], values[pair[2]]
					if control and isNumber(value) then
						control.commit(value)
					end
				end
				for _, key in { "skinColor", "selfColor", "hitboxColor" } do
					local hex, setColor = values[key], settingControls.colors[key]
					if setColor and typeof(hex) == "string" and #hex == 6 and tonumber(hex, 16) then
						local n = tonumber(hex, 16)
						setColor(Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256))
					end
				end
				for _, pair in TOGGLE_KEYS do
					local control, want = settingControls.toggles[pair[1]], values[pair[2]]
					if control and typeof(want) == "boolean" and control.api.supported and control.api.value ~= want then
						if control.onChange(want) ~= false then
							control.api.set(want, true)
						end
					end
				end
				if typeof(data.keys) == "table" then
					local menuKey, panicKey = keyFromName(data.keys.menu), keyFromName(data.keys.panic)
					if menuKey and panicKey and menuKey ~= panicKey then
						Settings.menuKey, Settings.panicKey = menuKey, panicKey
						settingControls.keys["Menu bind"].refresh()
						settingControls.keys["Panic key"].refresh()
						if rebindKeys then
							rebindKeys()
						end
					end
				end
				if typeof(data.keys) == "table" then
					local hitboxKey = keyFromName(data.keys.hitbox)
					if hitboxKey and hitboxKey ~= Settings.menuKey and hitboxKey ~= Settings.panicKey and settingControls.keys["Hitbox bind"] then
						Settings.hitboxKey = hitboxKey
						settingControls.keys["Hitbox bind"].refresh()
						Hitbox.bindKey()
					end
				end
				local win = data.window
				if typeof(win) == "table" and isNumber(win.x) and isNumber(win.y) and isNumber(win.w) and isNumber(win.h) then
					windowApi.set(Vector2.new(win.x, win.y), Vector2.new(win.w, win.h))
				end
				refreshHud()
				return true
			end

			local function saveConfig(name)
				if not ensureDirs() then
					return false
				end
				local ok, json = pcall(function()
					return HttpService:JSONEncode(snapshot())
				end)
				if not ok then
					return false
				end
				return (pcall(writefile, pathOf(name), json))
			end

			local function loadConfig(name)
				local ok, text = pcall(function()
					if isfile(pathOf(name)) then
						return readfile(pathOf(name))
					end
					return nil
				end)
				if not ok or typeof(text) ~= "string" then
					return false
				end
				local decoded, data = pcall(function()
					return HttpService:JSONDecode(text)
				end)
				if not decoded then
					return false
				end
				return applyData(data)
			end

			-------- list
			local nameBox = new("TextBox", {
				Name = "ConfigName",
				Size = UDim2.new(1, 0, 0, 38),
				LayoutOrder = nextOrder(),
				BackgroundColor3 = PANEL,
				BorderSizePixel = 0,
				ClearTextOnFocus = false,
				FontFace = UI_FONT,
				TextSize = 16,
				TextColor3 = WHITE,
				PlaceholderText = "Config name",
				PlaceholderColor3 = GRAY,
				Text = "",
				TextXAlignment = Enum.TextXAlignment.Left,
			}, manage)
			new("UICorner", { CornerRadius = UDim.new(0, 8) }, nameBox)
			new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, nameBox)
			local nameStroke = new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, nameBox)

			local listBox = frame({
				Name = "List",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = nextOrder(),
			}, listSection)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, listBox)
			local emptyLabel = label({
				Name = "Empty",
				Size = UDim2.new(1, 0, 0, 30),
				FontFace = MONO_FONT,
				TextSize = 13,
				Text = "NO CONFIGS YET",
				TextColor3 = GRAY,
				TextXAlignment = Enum.TextXAlignment.Left,
				LayoutOrder = 0,
			}, listBox)

			local autoToggle
			local rows = {}

			local function paintRows()
				for name, row in rows do
					local on = name == selected
					row.button.BackgroundColor3 = if on then Color3.fromRGB(32, 32, 32) else PANEL
					row.stroke.Transparency = if on then 0.45 else 0.84
					row.tag.Text = if name == autoloadName then "AUTOLOAD" else ""
				end
				if autoToggle then
					autoToggle.set(selected ~= nil and selected == autoloadName, true)
				end
			end

			local function select(name)
				selected = name
				if name then
					nameBox.Text = name
				end
				paintRows()
			end

			local function refreshList()
				for _, row in rows do
					row.button:Destroy()
				end
				table.clear(rows)
				knownNames = listConfigs()
				nameSet = {}
				autoloadName = readAutoload()
				for index, name in knownNames do
					nameSet[name] = true
					local button = new("TextButton", {
						Name = name,
						Text = "",
						AutoButtonColor = false,
						Size = UDim2.new(1, 0, 0, 36),
						LayoutOrder = index,
						BackgroundColor3 = PANEL,
						BorderSizePixel = 0,
						SelectionImageObject = noSelectionImage,
					}, listBox)
					new("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
					local stroke = new("UIStroke", { Color = WHITE, Transparency = 0.84, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
					label({
						Position = UDim2.fromOffset(14, 0),
						Size = UDim2.new(1, -120, 1, 0),
						FontFace = UI_FONT,
						TextSize = 16,
						Text = name,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextXAlignment = Enum.TextXAlignment.Left,
					}, button)
					local tag = label({
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -14, 0.5, 0),
						Size = UDim2.fromOffset(90, 16),
						FontFace = MONO_FONT,
						TextSize = 12,
						Text = "",
						TextColor3 = GRAY,
						TextXAlignment = Enum.TextXAlignment.Right,
					}, button)
					button.Activated:Connect(function()
						select(name)
					end)
					rows[name] = { button = button, stroke = stroke, tag = tag }
				end
				emptyLabel.Visible = #knownNames == 0
				if selected and not nameSet[selected] then
					selected = nil
				end
				paintRows()
			end

			nameBox.Focused:Connect(function()
				nameStroke.Transparency = 0.45
			end)
			nameBox.FocusLost:Connect(function()
				nameStroke.Transparency = 0.84
				local name = cleanName(nameBox.Text)
				nameBox.Text = name
				selected = if nameSet[name] then name else nil
				paintRows()
			end)

			-------- buttons
			local buttonRow = frame({
				Name = "Buttons",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 38),
				LayoutOrder = nextOrder(),
			}, manage)
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}, buttonRow)

			local function smallButton(order, text, primary, confirmFor, run)
				local button = new("TextButton", {
					Name = text,
					AutoButtonColor = false,
					Size = UDim2.new(1 / 3, -6, 1, 0),
					LayoutOrder = order,
					BackgroundColor3 = if primary then WHITE else PANEL,
					BorderSizePixel = 0,
					FontFace = UI_FONT,
					TextSize = 16,
					TextColor3 = if primary then BODY else WHITE,
					Text = text,
					SelectionImageObject = noSelectionImage,
				}, buttonRow)
				new("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
				local stroke = new("UIStroke", {
					Color = WHITE,
					Transparency = if primary then 1 else 0.84,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}, button)
				local hoverS = spring(0, 18, function(h)
					if primary then
						button.BackgroundColor3 = WHITE:Lerp(Color3.fromRGB(205, 205, 205), h)
					else
						button.BackgroundColor3 = PANEL:Lerp(Color3.fromRGB(34, 34, 34), h)
						stroke.Transparency = 0.84 - 0.25 * h
					end
				end)
				button.MouseEnter:Connect(function()
					push(hoverS, 1)
				end)
				button.MouseLeave:Connect(function()
					push(hoverS, 0)
				end)
				local armed, token = false, 0
				button.Activated:Connect(function()
					token += 1
					local ask = if confirmFor then confirmFor() else nil
					if ask and not armed then
						armed = true
						button.Text = ask
						local mine = token
						task.delay(3, function()
							if armed and token == mine and button.Parent then
								armed = false
								button.Text = text
							end
						end)
						return
					end
					armed = false
					button.Text = text
					run()
				end)
			end

			local function currentName()
				return cleanName(nameBox.Text)
			end

			smallButton(1, "Save", true, function()
				if nameSet[currentName()] then
					return "OVERWRITE?"
				end
				return nil
			end, function()
				if not canStore then
					return setStatus("File access not supported")
				end
				local name = currentName()
				if name == "" then
					return setStatus("Enter a name first")
				end
				if saveConfig(name) then
					refreshList()
					select(name)
					setStatus('Saved "' .. name .. '"')
				else
					setStatus("Save failed")
				end
			end)
			smallButton(2, "Load", false, nil, function()
				local name = currentName()
				if not nameSet[name] then
					return setStatus("Select a saved config")
				end
				select(name)
				setStatus(if loadConfig(name) then 'Loaded "' .. name .. '"' else "Load failed")
			end)
			smallButton(3, "Delete", false, function()
				if nameSet[currentName()] then
					return "CONFIRM"
				end
				return nil
			end, function()
				local name = currentName()
				if not nameSet[name] then
					return setStatus("Select a saved config")
				end
				if not canDelete then
					return setStatus("Delete not supported")
				end
				if pcall(delfile, pathOf(name)) then
					if autoloadName == name then
						writeAutoload("")
					end
					selected = nil
					nameBox.Text = ""
					refreshList()
					setStatus('Deleted "' .. name .. '"')
				else
					setStatus("Delete failed")
				end
			end)

			-------- options
			autoToggle = toggleRow(manage, "Autoload selected", function(on)
				if not canStore then
					return false, "NO FILE ACCESS"
				end
				local name = selected
				if on then
					if not name or not nameSet[name] then
						return false, "SELECT A CONFIG"
					end
					if not writeAutoload(name) then
						return false, "FAILED"
					end
					autoloadName = name
					setStatus('Autoload: "' .. name .. '"')
				else
					if not writeAutoload("") then
						return false, "FAILED"
					end
					autoloadName = nil
					setStatus("Autoload off")
				end
				paintRows()
			end)
			local windowToggle = toggleRow(manage, "Save menu position", function(on)
				includeWindow = on
			end)
			windowToggle.set(true, true)

			refreshList()

			startupHook = function()
				local name = readAutoload()
				if name and nameSet[name] then
					selected = name
					if loadConfig(name) then
						paintRows()
					end
				end
			end
		end

		---------------------------------------------------------------- Avatar page
		local avatarIndex = table.find(MENU_TABS, "Avatar")
		if avatarIndex then
			local avScroll = new("ScrollingFrame", {
				Name = "Scroll",
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 2,
				ScrollBarImageColor3 = WHITE,
				ScrollBarImageTransparency = 0.6,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Selectable = false,
			}, pages[avatarIndex])
			new("UIPadding", {
				PaddingLeft = UDim.new(0, 26),
				PaddingRight = UDim.new(0, 26),
				PaddingTop = UDim.new(0, 8),
				PaddingBottom = UDim.new(0, 24),
			}, avScroll)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 14) }, avScroll)
			smoothRegister(avScroll)

			local avStatus = label({
				Name = "Status",
				Size = UDim2.new(1, 0, 0, 18),
				FontFace = MONO_FONT,
				TextSize = 12,
				Text = "",
				TextColor3 = GRAY,
				TextXAlignment = Enum.TextXAlignment.Left,
				LayoutOrder = -1,
			}, avScroll)
			local avToken = 0
			local function say(text)
				avToken += 1
				local mine = avToken
				avStatus.Text = string.upper(text)
				task.delay(4, function()
					if avToken == mine and avStatus.Parent then
						avStatus.Text = ""
					end
				end)
			end

			-------- shared building blocks
			local function strokeOf(inst, transparency)
				return new("UIStroke", {
					Color = WHITE,
					Transparency = transparency or 0.84,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}, inst)
			end

			local function textBox(parent, placeholder, size, order, position, anchor)
				local box = new("TextBox", {
					Size = size,
					Position = position or UDim2.new(),
					AnchorPoint = anchor or Vector2.zero,
					LayoutOrder = order or 0,
					BackgroundColor3 = PANEL,
					BorderSizePixel = 0,
					ClearTextOnFocus = false,
					FontFace = UI_FONT,
					TextSize = 15,
					TextColor3 = WHITE,
					PlaceholderText = placeholder,
					PlaceholderColor3 = GRAY,
					Text = "",
					TextXAlignment = Enum.TextXAlignment.Left,
					ClipsDescendants = true,
				}, parent)
				new("UICorner", { CornerRadius = UDim.new(0, 8) }, box)
				new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, box)
				local stroke = strokeOf(box)
				box.Focused:Connect(function()
					stroke.Transparency = 0.45
				end)
				box.FocusLost:Connect(function()
					stroke.Transparency = 0.84
				end)
				return box
			end

			local function inputRow(parent, text, placeholder)
				local row = frame({ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = nextOrder() }, parent)
				label({
					Size = UDim2.new(0.34, 0, 1, 0),
					FontFace = UI_FONT,
					TextSize = 16,
					Text = text,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, row)
				return textBox(row, placeholder, UDim2.new(0.66, -8, 1, 0), 0, UDim2.new(1, 0, 0.5, 0), Vector2.new(1, 0.5))
			end

			local function buttonGroup(parent, specs)
				local group = frame({ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = nextOrder() }, parent)
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 8),
				}, group)
				local count = #specs
				for index, spec in specs do
					local primary = spec.primary
					local button = new("TextButton", {
						Name = spec.text,
						AutoButtonColor = false,
						Size = UDim2.new(1 / count, -(8 * (count - 1)) / count, 1, 0),
						LayoutOrder = index,
						BackgroundColor3 = if primary then WHITE else PANEL,
						BorderSizePixel = 0,
						FontFace = UI_FONT,
						TextSize = 16,
						TextColor3 = if primary then BODY else WHITE,
						Text = spec.text,
						SelectionImageObject = noSelectionImage,
					}, group)
					new("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
					local stroke = strokeOf(button, if primary then 1 else 0.84)
					local hoverS = spring(0, 18, function(h)
						if primary then
							button.BackgroundColor3 = WHITE:Lerp(Color3.fromRGB(205, 205, 205), h)
						else
							button.BackgroundColor3 = PANEL:Lerp(Color3.fromRGB(34, 34, 34), h)
							stroke.Transparency = 0.84 - 0.25 * h
						end
					end)
					button.MouseEnter:Connect(function()
						push(hoverS, 1)
					end)
					button.MouseLeave:Connect(function()
						push(hoverS, 0)
					end)
					local running = false
					button.Activated:Connect(function()
						if running then
							return
						end
						running = true
						task.spawn(function()
							local ok, err = pcall(spec.run)
							running = false
							if not ok then
								say("Failed")
							end
						end)
					end)
				end
			end

			local function report(ok, reason, success)
				say(if ok then success else (reason or "Failed"))
			end

			-------- Skin
			local SWATCHES = {
				Color3.fromRGB(0, 0, 0), Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 190), Color3.fromRGB(128, 128, 128),
				Color3.fromRGB(48, 48, 48), Color3.fromRGB(255, 71, 71), Color3.fromRGB(255, 146, 51),
				Color3.fromRGB(255, 214, 51), Color3.fromRGB(150, 230, 64), Color3.fromRGB(51, 190, 90), Color3.fromRGB(38, 214, 190),
				Color3.fromRGB(64, 190, 255), Color3.fromRGB(64, 110, 255), Color3.fromRGB(128, 80, 255),
				Color3.fromRGB(190, 90, 255), Color3.fromRGB(255, 100, 190), Color3.fromRGB(255, 214, 170), Color3.fromRGB(200, 140, 100),
				Color3.fromRGB(140, 90, 40), Color3.fromRGB(100, 70, 40),
			}
			local skin = section("Skin", avScroll)

			local rainbowToggle, speedRow, swatchRow
			local customToggle = toggleRow(skin, "Custom Skin Color", function(on)
				Settings.customSkin = on
				swatchRow.setEnabled(on)
				rainbowToggle.setEnabled(on)
				speedRow.setEnabled(on and Settings.rainbowSkin)
				Avatar.refreshSkin()
				refreshHud()
			end)

			swatchRow = colorRow(skin, "Skin Color", SWATCHES, function()
				return Settings.skinColor
			end, function(color)
				Settings.skinColor = color
				Avatar.refreshSkin()
			end)
			-- colors outside the palette (from a config) simply show no selection
			avatarApi.setColor = function(color)
				Settings.skinColor = color
				swatchRow.refresh()
				Avatar.refreshSkin()
			end
			avatarApi.palette = SWATCHES
			settingControls.colors.skinColor = avatarApi.setColor

			rainbowToggle = toggleRow(skin, "Rainbow Skin", function(on)
				Settings.rainbowSkin = on
				speedRow.setEnabled(on and Settings.customSkin)
				Avatar.refreshSkin()
				refreshHud()
			end)
			speedRow = sliderRow(skin, "Rainbow Speed", {
				min = 0.05, max = 2, step = 0.05, decimals = 2,
				get = function() return Settings.rainbowSpeed end,
				set = function(v) Settings.rainbowSpeed = v end,
			})
			swatchRow.setEnabled(false, true)
			rainbowToggle.setEnabled(false, true)
			speedRow.setEnabled(false, true)

			buttonGroup(skin, { {
				text = "Reset All",
				run = function()
					local rainbow = settingControls.toggles["Rainbow Skin"]
					local custom = settingControls.toggles["Custom Skin Color"]
					rainbow.onChange(false)
					rainbow.api.set(false, true)
					custom.onChange(false)
					custom.api.set(false, true)
					settingControls.sliders["Rainbow Speed"].commit(0.25)
					Settings.skinColor = SWATCHES[2]
					swatchRow.refresh()
					say("Skin reset")
				end,
			} })

			-------- Copy outfit
			local copy = section("Copy Outfit", avScroll)
			local nameInput = inputRow(copy, "Or username…", "Roblox username or…")
			buttonGroup(copy, {
				{
					text = "Copy Outfit",
					primary = true,
					run = function()
						local name = string.match(nameInput.Text, "^%s*(.-)%s*$") or ""
						if name == "" then
							return say("Enter a username")
						end
						say("Copying…")
						local ok, reason = Avatar.copyUsername(name)
						report(ok, reason, 'Copied "' .. name .. '"')
					end,
				},
				{
					text = "Reset Outfit",
					run = function()
						say("Resetting…")
						report(Avatar.resetOutfit(), "Reset failed", "Outfit reset")
					end,
				},
			})

			local searchRow = frame({ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = nextOrder() }, copy)
			local searchBox = textBox(searchRow, "Search players", UDim2.new(1, -96, 1, 0))
			local countLabel = label({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(88, 16),
				FontFace = MONO_FONT,
				TextSize = 12,
				Text = "",
				TextColor3 = GRAY,
				TextXAlignment = Enum.TextXAlignment.Right,
			}, searchRow)
			local playerList = frame({
				Name = "Players",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = nextOrder(),
			}, copy)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, playerList)

			local playerRows = {}
			local rebuildToken = 0
			local function rebuildPlayers()
				rebuildToken += 1
				local mine = rebuildToken
				task.defer(function()
					if mine ~= rebuildToken or Janitor.dead then
						return
					end
					for _, row in playerRows do
						row:Destroy()
					end
					table.clear(playerRows)
					local query = string.lower(searchBox.Text)
					local others = {}
					for _, other in Players:GetPlayers() do
						if other ~= player then
							table.insert(others, other)
						end
					end
					table.sort(others, function(a, b)
						return string.lower(a.DisplayName) < string.lower(b.DisplayName)
					end)
					local shown = 0
					for _, other in others do
						if query == "" or string.find(string.lower(other.Name), query, 1, true) or string.find(string.lower(other.DisplayName), query, 1, true) then
							shown += 1
							local row = frame({ Name = other.Name, BackgroundColor3 = PANEL, Size = UDim2.new(1, 0, 0, 52), LayoutOrder = shown }, playerList)
							new("UICorner", { CornerRadius = UDim.new(0, 8) }, row)
							strokeOf(row)
							local avatarImage = new("ImageLabel", {
								BackgroundColor3 = BODY,
								BorderSizePixel = 0,
								Position = UDim2.fromOffset(8, 8),
								Size = UDim2.fromOffset(36, 36),
								Image = "rbxthumb://type=AvatarHeadShot&id=" .. other.UserId .. "&w=150&h=150",
							}, row)
							new("UICorner", { CornerRadius = UDim.new(1, 0) }, avatarImage)
							label({
								Position = UDim2.fromOffset(54, 7),
								Size = UDim2.new(1, -150, 0, 20),
								FontFace = UI_FONT,
								TextSize = 16,
								Text = other.DisplayName,
								TextTruncate = Enum.TextTruncate.AtEnd,
								TextXAlignment = Enum.TextXAlignment.Left,
							}, row)
							label({
								Position = UDim2.fromOffset(54, 27),
								Size = UDim2.new(1, -150, 0, 16),
								FontFace = MONO_FONT,
								TextSize = 12,
								Text = "@" .. other.Name,
								TextColor3 = GRAY,
								TextTruncate = Enum.TextTruncate.AtEnd,
								TextXAlignment = Enum.TextXAlignment.Left,
							}, row)
							local copyButton = new("TextButton", {
								AutoButtonColor = false,
								AnchorPoint = Vector2.new(1, 0.5),
								Position = UDim2.new(1, -10, 0.5, 0),
								Size = UDim2.fromOffset(70, 30),
								BackgroundColor3 = WHITE,
								BorderSizePixel = 0,
								FontFace = UI_FONT,
								TextSize = 14,
								TextColor3 = BODY,
								Text = "COPY",
								SelectionImageObject = noSelectionImage,
							}, row)
							new("UICorner", { CornerRadius = UDim.new(0, 6) }, copyButton)
							local busy = false
							copyButton.Activated:Connect(function()
								if busy then
									return
								end
								busy = true
								task.spawn(function()
									say("Copying…")
									local ok, reason = Avatar.copyPlayer(other)
									report(ok, reason, 'Copied "' .. other.DisplayName .. '"')
									busy = false
								end)
							end)
							playerRows[other] = row
						end
					end
					countLabel.Text = #others .. (if #others == 1 then " PLAYER" else " PLAYERS")
				end)
			end
			searchBox:GetPropertyChangedSignal("Text"):Connect(rebuildPlayers)
			connectTracked(Players.PlayerAdded, rebuildPlayers)
			connectTracked(Players.PlayerRemoving, rebuildPlayers)
			rebuildPlayers()

			-------- Accessories
			local accessories = section("Accessories", avScroll)
			local accessoryInput = inputRow(accessories, "Accessory ID", "hat, hair, wings…")
			buttonGroup(accessories, {
				{
					text = "Wear",
					primary = true,
					run = function()
						local id = Avatar.parseAssetId(accessoryInput.Text)
						if not id then
							return say("Enter an accessory id")
						end
						say("Loading…")
						local ok, reason = Avatar.wearAccessory(id)
						report(ok, reason, "Accessory worn")
					end,
				},
				{
					text = "Remove All",
					run = function()
						report(Avatar.removeAccessories(), "Failed", "Accessories removed")
					end,
				},
			})

			-------- Clothing
			local clothing = section("Clothing", avScroll)
			local shirtInput = inputRow(clothing, "Shirt ID", "asset id or link")
			local pantsInput = inputRow(clothing, "Pants ID", "asset id or link")
			buttonGroup(clothing, {
				{
					text = "Apply",
					primary = true,
					run = function()
						local shirtId, pantsId = Avatar.parseAssetId(shirtInput.Text), Avatar.parseAssetId(pantsInput.Text)
						if not shirtId and not pantsId then
							return say("Enter a shirt or pants id")
						end
						say("Loading…")
						local ok, reason = true, nil
						if shirtId then
							ok, reason = Avatar.applyClothing("Shirt", "ShirtTemplate", shirtId)
						end
						if ok and pantsId then
							ok, reason = Avatar.applyClothing("Pants", "PantsTemplate", pantsId)
						end
						report(ok, reason, "Clothing applied")
					end,
				},
				{
					text = "Reset Clothing",
					run = function()
						Avatar.resetClothing()
						say("Clothing reset")
					end,
				},
			})

			-------- Body
			local body_ = section("Body", avScroll)
			toggleRow(body_, "Headless", function(on)
				Settings.headless = on
				Avatar.setHeadless(on)
				refreshHud()
			end)
			toggleRow(body_, "Korblox Right Leg", function(on)
				if on then
					local ok, reason = Avatar.applyKorblox()
					if not ok then
						say(reason)
						return false, reason
					end
				else
					Avatar.restoreKorblox()
				end
				Settings.korblox = on
				refreshHud()
			end)
		end

		---------------------------------------------------------------- Visuals page
		local visualsIndex = table.find(MENU_TABS, "Visuals")
		if visualsIndex then
			local builtPage, pageError = pcall(function()
			local vScroll = new("ScrollingFrame", {
				Name = "Scroll",
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 2,
				ScrollBarImageColor3 = WHITE,
				ScrollBarImageTransparency = 0.6,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Selectable = false,
			}, pages[visualsIndex])
			new("UIPadding", {
				PaddingLeft = UDim.new(0, 26),
				PaddingRight = UDim.new(0, 26),
				PaddingTop = UDim.new(0, 8),
				PaddingBottom = UDim.new(0, 24),
			}, vScroll)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 14) }, vScroll)
			smoothRegister(vScroll)

			local PALETTE = {
				Color3.fromRGB(0, 0, 0), Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 190), Color3.fromRGB(128, 128, 128),
				Color3.fromRGB(48, 48, 48), Color3.fromRGB(255, 71, 71), Color3.fromRGB(255, 146, 51),
				Color3.fromRGB(255, 214, 51), Color3.fromRGB(150, 230, 64), Color3.fromRGB(51, 190, 90), Color3.fromRGB(38, 214, 190),
				Color3.fromRGB(64, 190, 255), Color3.fromRGB(120, 160, 255), Color3.fromRGB(64, 110, 255), Color3.fromRGB(128, 80, 255),
				Color3.fromRGB(190, 90, 255), Color3.fromRGB(255, 100, 190), Color3.fromRGB(255, 214, 170), Color3.fromRGB(200, 140, 100),
				Color3.fromRGB(140, 90, 40), Color3.fromRGB(100, 70, 40),
			}

			-- toggle bound to a Settings key. after(on) may return false (and a reason) to refuse the change.
			local function flag(parent, text, key, after)
				local api = toggleRow(parent, text, function(on)
					Settings[key] = on
					if after then
						local ok, reason = after(on)
						if ok == false then
							Settings[key] = not on
							return false, reason or "UNSUPPORTED"
						end
					end
					refreshHud()
				end)
				api.set(Settings[key], true)
				return api
			end

			local function numberSlider(parent, text, key, min, max, step, decimals, after)
				return sliderRow(parent, text, {
					min = min, max = max, step = step, decimals = decimals,
					get = function() return Settings[key] end,
					set = function(v)
						Settings[key] = v
						if after then
							after(v)
						end
					end,
				})
			end

			local function colorPicker(parent, title, key, after, host)
				local api
				api = colorRow(parent, title, PALETTE, function()
					return Settings[key]
				end, function(color)
					Settings[key] = color
					if after then
						after(color)
					end
				end, host)
				settingControls.colors[key] = function(color)
					Settings[key] = color
					api.refresh()
					if after then
						after(color)
					end
				end
				return api
			end

			---------------- Main tab
			local builtMain, mainError = pcall(function()
			local mainIndex = table.find(MENU_TABS, "Main")
			if mainIndex then
				local mScroll = new("ScrollingFrame", {
					Name = "Scroll",
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Size = UDim2.fromScale(1, 1),
					CanvasSize = UDim2.new(),
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ScrollBarThickness = 2,
					ScrollBarImageColor3 = WHITE,
					ScrollBarImageTransparency = 0.6,
					ScrollingDirection = Enum.ScrollingDirection.Y,
					Selectable = false,
				}, pages[mainIndex])
				new("UIPadding", {
					PaddingLeft = UDim.new(0, 26),
					PaddingRight = UDim.new(0, 26),
					PaddingTop = UDim.new(0, 8),
					PaddingBottom = UDim.new(0, 24),
				}, mScroll)
				new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 14) }, mScroll)
				smoothRegister(mScroll)

				local hb = section("Hitbox", mScroll)
				local hbToggle = flag(hb, "Hitbox", "hitbox", function(on)
					if not on then
						Hitbox.clear()
					end
					Hitbox.paintStatus()
				end)
				Hitbox.syncToggle = function(on)
					hbToggle.set(on, true)
				end
				numberSlider(hb, "Hitbox Size", "hitboxSize", 3, 20, 1, 0)
				flag(hb, "Hitbox Team Check", "hitboxTeamCheck")
				flag(hb, "Hitbox Smart Mode", "hitboxSmart")
				flag(hb, "Hitbox Size Scaling", "hitboxScaling")
				local hbAlpha, hbColor
				flag(hb, "Show Hitbox Visuals", "hitboxVisuals", function(on)
					hbAlpha.setEnabled(on)
					hbColor.setEnabled(on)
				end)
				hbAlpha = numberSlider(hb, "Hitbox Transparency", "hitboxAlpha", 0, 0.95, 0.05, 2)
				hbColor = colorPicker(hb, "Hitbox Color", "hitboxColor", nil)
				hbAlpha.setEnabled(false, true)
				hbColor.setEnabled(false, true)

			end
			end)
			if not builtMain then
				reportError("Main page", mainError)
			end

			---------------- Boxes (order of creation is the order inside the page)
			local playerEsp = section("Player ESP", vScroll)
			local elements = section("ESP Elements", vScroll)
			local bosses = section("Bosses", vScroll)
			local combat = section("Combat Visuals", vScroll)
			local world = section("World", vScroll)

			local espSubs = {}
			local function refreshEspDim()
				local on = Settings.espPlayers or Settings.espBosses
				for _, sub in espSubs do
					sub.setEnabled(on)
				end
			end

			---------------- Player ESP
			flag(playerEsp, "Player ESP", "espPlayers", refreshEspDim)
			table.insert(espSubs, flag(playerEsp, "State Colors", "espStateColors"))
			table.insert(espSubs, numberSlider(playerEsp, "ESP Distance", "espMaxDist", 50, 3000, 10, 0))

			---------------- ESP Elements
			for _, item in {
				{ "Boxes", "espBoxes" }, { "Names", "espNames" }, { "Health Bars", "espHealth" }, { "Distance", "espDistance" },
				{ "Skeleton", "espSkeleton" }, { "Tracers", "espTracers" }, { "Chams", "espChams" },
			} do
				table.insert(espSubs, flag(elements, item[1], item[2]))
			end

			---------------- Bosses
			flag(bosses, "Boss ESP", "espBosses", refreshEspDim)
			flag(bosses, "Boss Alert", "bossAlert")
			for _, sub in espSubs do
				sub.setEnabled(false, true)
			end

			---------------- Combat Visuals
			flag(combat, "Hit Numbers", "hitNumbers")
			flag(combat, "No Camera Shake", "noShake", function(on)
				return Visuals.setNoShake(on)
			end)
			flag(combat, "No Hit Effects", "noHitFx", function(on)
				return Visuals.setNoHitFx(on)
			end)

			---------------- World
			flag(world, "Fullbright", "fullbright", function()
				Visuals.applyNow()
			end)
			local timeSlider, cloudSlider
			flag(world, "Custom Time", "customTime", function(on)
				timeSlider.setEnabled(on)
				cloudSlider.setEnabled(on)
				Visuals.applyNow()
			end)
			timeSlider = numberSlider(world, "Time of Day", "timeOfDay", 0, 24, 0.25, 2)
			cloudSlider = numberSlider(world, "Cloud Cover", "cloudCover", 0, 1, 0.05, 2)
			timeSlider.setEnabled(false, true)
			cloudSlider.setEnabled(false, true)

			---------------- HUD
			local hud = section("HUD", vScroll)
			local radarSize, radarRange
			flag(hud, "Player List", "playerList")
			flag(hud, "Radar", "radar", function(on)
				radarSize.setEnabled(on)
				radarRange.setEnabled(on)
			end)
			radarSize = numberSlider(hud, "Radar Size", "radarSize", 100, 260, 5, 0)
			radarRange = numberSlider(hud, "Radar Range", "radarRange", 50, 500, 10, 0)
			radarSize.setEnabled(false, true)
			radarRange.setEnabled(false, true)

			---------------- Self
			local selfSection = section("Self", vScroll)
			local selfColor
			flag(selfSection, "Self Glow", "selfGlow", function(on)
				Visuals.refreshSelf()
				selfColor.setEnabled(on)
			end)
			selfColor = colorPicker(selfSection, "Self Color", "selfColor", function()
				Visuals.recolorSelf()
			end)
			selfColor.setEnabled(false, true)

			end)
			if not builtPage then
				reportError("Visuals page", pageError)
			end
		end

		-------------------------------------------------- Responsive columns: a wide window shows two columns of sections
		local COLUMNS_ON, COLUMNS_OFF = 760, 720 -- content width in design pixels (with hysteresis)

		local function columnize(scrollFrame)
			local list = scrollFrame:FindFirstChildOfClass("UIListLayout")
			local gap = if list then list.Padding.Offset else 14
			local sections = {}
			for _, child in scrollFrame:GetChildren() do
				if child:IsA("Frame") and child:FindFirstChild("Header") and child:FindFirstChild("Content") then
					table.insert(sections, child)
				end
			end
			if #sections < 2 then
				return
			end
			table.sort(sections, function(a, b)
				return a.LayoutOrder < b.LayoutOrder
			end)
			local holder = new("Frame", {
				Name = "Columns",
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = sections[1].LayoutOrder,
				Visible = false,
			}, scrollFrame)
			local cols = {}
			for i = 1, 2 do
				cols[i] = new("Frame", {
					Name = "Column" .. i,
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Position = if i == 1 then UDim2.new() else UDim2.new(0.5, gap / 2, 0, 0),
					Size = UDim2.new(0.5, -gap / 2, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
				}, holder)
				new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, gap) }, cols[i])
			end
			-- fixed row heights are known up front, so the balance does not depend on a layout pass
			local function estimate(box)
				local total = 38
				local content = box:FindFirstChild("Content")
				if content and content.Visible then
					for _, row in content:GetChildren() do
						if row:IsA("GuiObject") then
							local h = row.Size.Y.Offset
							total += (if h > 0 then h else 110) + 6
						end
					end
				end
				return total
			end
			local mode = 1
			local function apply(want)
				if want == mode then
					return
				end
				mode = want
				if want == 1 then
					for _, box in sections do
						box.Parent = scrollFrame
					end
					holder.Visible = false
				else
					local heights = { 0, 0 }
					for _, box in sections do
						local c = box:GetAttribute("Column") or (if heights[1] <= heights[2] then 1 else 2)
						box.Parent = cols[c]
						heights[c] += estimate(box) + gap
					end
					holder.Visible = true
				end
			end
			local function evaluate()
				local width = scrollFrame.AbsoluteSize.X / rootScale.Scale
				if width <= 0 then
					return
				end
				apply(if width >= (if mode == 2 then COLUMNS_OFF else COLUMNS_ON) then 2 else 1)
			end
			scrollFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(evaluate)
			task.defer(evaluate)
		end

		-- Which box sits where: order in the list is the order on the page, the number is the column in the two-column view
		local BOX_LAYOUT = {
			Settings = { { "Camera", 1 }, { "Performance", 1 }, { "Interface", 2 }, { "Overlays", 2 }, { "Keybinds", 2 }, { "Session", 2 } },
			Visuals = {
				{ "Player ESP", 1 }, { "ESP Elements", 1 }, { "Bosses", 1 }, { "Combat Visuals", 2 },
				{ "World", 2 }, { "HUD", 1 }, { "Self", 2 },
			},
			Avatar = { { "Clothing", 1 }, { "Accessories", 1 }, { "Copy Outfit", 1 }, { "Skin", 2 }, { "Body", 2 } },
			Main = { { "Hitbox", 1 } },
			Configs = { { "Manage", 1 }, { "Saved configs", 2 } },
		}
		for tabName, layout in BOX_LAYOUT do
			local page = pages[table.find(MENU_TABS, tabName) or 0]
			local pageScroll = page and page:FindFirstChildOfClass("ScrollingFrame")
			if pageScroll then
				for rank, item in layout do
					local box = pageScroll:FindFirstChild(item[1])
					if box then
						box.LayoutOrder = rank
						box:SetAttribute("Column", item[2])
					end
				end
			end
		end

		for _, page in pages do
			for _, child in page:GetChildren() do
				if child:IsA("ScrollingFrame") then
					columnize(child)
				end
			end
		end
	end

	-------------------------------------------------- Credits page
	local creditsIndex = table.find(MENU_TABS, "Credits")
	if creditsIndex then
		local scroll = new("ScrollingFrame", {
			Name = "Scroll",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = WHITE,
			ScrollBarImageTransparency = 0.6,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Selectable = false,
		}, pages[creditsIndex])
		smoothRegister(scroll)
		new("UIPadding", { PaddingLeft = UDim.new(0, 26), PaddingRight = UDim.new(0, 26), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 24) }, scroll)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12) }, scroll)

		local creditOrder = 0
		local function nextOrder()
			creditOrder += 1
			return creditOrder
		end

		label({
			Name = "Wordmark",
			Size = UDim2.new(1, 0, 0, 38),
			FontFace = TITLE_FONT,
			TextSize = 30,
			Text = "INFINITY",
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = nextOrder(),
		}, scroll)
		label({
			Name = "Tagline",
			Size = UDim2.new(1, 0, 0, 20),
			FontFace = MONO_FONT,
			TextSize = 14,
			Text = "BUILT FOR FIGHT IN A SCHOOL",
			TextColor3 = GRAY,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = nextOrder(),
		}, scroll)

		local function creditRow(title, value)
			local valueLabel
			local row = frame({ Name = title, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), LayoutOrder = nextOrder() }, scroll)
			frame({ BackgroundTransparency = 0.92, Size = UDim2.new(1, 0, 0, 1) }, row)
			label({
				Position = UDim2.fromOffset(0, 8),
				Size = UDim2.new(1, 0, 0, 16),
				FontFace = MONO_FONT,
				TextSize = 13,
				Text = string.upper(title),
				TextColor3 = GRAY,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			valueLabel = label({
				Position = UDim2.fromOffset(0, 26),
				Size = UDim2.new(1, 0, 0, 22),
				FontFace = UI_FONT,
				TextSize = 18,
				Text = value,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			return valueLabel
		end

		creditRow("Developer", "Unknown")
		creditRow("Game", "Fight in a School")
		creditRow("Version", "333")
		menuKeyValue = creditRow("Menu key", keyDisplayName(Settings.menuKey) .. "  -  hide / show")
		creditRow("Signed in as", player.DisplayName .. "  (@" .. player.Name .. ")")

		label({
			Name = "Footer",
			Size = UDim2.new(1, 0, 0, 36),
			FontFace = UI_FONT,
			TextSize = 14,
			Text = "Thanks for using Infinity. Have fun and stay sharp.",
			TextColor3 = GRAY,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			LayoutOrder = nextOrder(),
		}, scroll)
	end

	-------------------------------------------------- Profil unten links (nur die Form)
	local profile = frame({
		Name = "Profile",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(1, -20, 0, PROFILE_H),
		BackgroundTransparency = 1,
	}, sidebar)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, profile)
	local profileStroke = new("UIStroke", { Color = WHITE, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, profile)
	local avatarSlot = new("ImageLabel", {
		Name = "AvatarSlot",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = Color3.fromRGB(26, 26, 26),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", player.UserId),
		ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
	}, profile)
	round(avatarSlot)
	local avatarStroke = new("UIStroke", { Color = WHITE, Transparency = 1 }, avatarSlot)
	-- Profil: oben der Anzeigename (frei wählbar), darunter der echte Benutzername; beide schrumpfen bei langen Namen statt abgeschnitten zu werden
	local nameLabel = label({
		Name = "DisplayName",
		Position = UDim2.fromOffset(68, 11),
		Size = UDim2.new(1, -78, 0, 22),
		FontFace = UI_FONT,
		TextSize = 17,
		TextScaled = true,
		Text = player.DisplayName,
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, profile)
	new("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 12 }, nameLabel)
	local subLabel = label({
		Name = "Username",
		Position = UDim2.fromOffset(68, 35),
		Size = UDim2.new(1, -78, 0, 18),
		FontFace = UI_FONT,
		TextSize = 14,
		TextScaled = true,
		Text = player.Name,
		TextColor3 = GRAY,
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, profile)
	new("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 12 }, subLabel)
	-- Version komplett unten rechts im Menü (blendet beim Größe-Ziehen aus, dort steht dann die Größe)
	local versionLabel = label({
		Name = "Version",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -30, 1, -8),
		Size = UDim2.fromOffset(80, 18),
		FontFace = MONO_FONT,
		TextSize = 15,
		Text = "v333",
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 5,
	}, body)

	-------------------------------------------------- Griff unten rechts (größer/kleiner ziehen)
	local resizer = frame({ Name = "Resize", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -4), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Active = true, ZIndex = 5 }, body)
	local resizeDots = {}
	for r = 0, 2 do
		for c = 2 - r, 2 do
			local d = frame({ AnchorPoint = CENTER, Position = UDim2.fromOffset(6 + c * 5, 6 + r * 5), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1 }, resizer)
			table.insert(resizeDots, d)
		end
	end
	local sizeLabel = label({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -30, 1, -8),
		Size = UDim2.fromOffset(120, 18),
		FontFace = MONO_FONT,
		TextSize = 15,
		Text = "",
		TextColor3 = GRAY,
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 5,
	}, body)

	-------------------------------------------------- Rahmen-Effekte (Leuchten, Klammern, Griffe)
	local fx = {}
	local function paintChrome()
		local a = fx.alpha.value
		local boost = math.max(fx.move.value, fx.resize.value)
		for k, g in glowParts do
			g.BackgroundTransparency = 1 - GLOW[k] * a * (1 + boost)
		end
		local o = 7 + (if REDUCED then 0 else 26 * (1 - a))
		for _, b in brackets do
			b.frame.Position = UDim2.new(b.x, if b.x == 0 then -o else o, b.y, if b.y == 0 then -o else o)
			b.frame.BackgroundTransparency = 1 - a * (0.45 + 0.4 * boost)
		end
		local gripBright = 0.35 + 0.6 * math.max(fx.top.value, fx.move.value)
		for _, d in gripDots do
			d.BackgroundTransparency = 1 - gripBright * a
		end
		local resizeBright = 0.35 + 0.6 * math.max(fx.res.value, fx.resize.value)
		for _, d in resizeDots do
			d.BackgroundTransparency = 1 - resizeBright * a
		end
		sizeLabel.TextTransparency = 1 - 0.8 * fx.resize.value
		versionLabel.TextTransparency = 1 - 0.55 * a * (1 - fx.resize.value)
	end
	fx.alpha = spring(0, 6, paintChrome)
	fx.move = spring(0, 12, paintChrome)
	fx.resize = spring(0, 12, paintChrome)
	fx.top = spring(0, 14, paintChrome)
	fx.res = spring(0, 14, paintChrome)
	paintChrome()

	local profileAlpha = spring(0, 8, function(a)
		profile.BackgroundTransparency = 1 - 0.035 * a
		profileStroke.Transparency = 1 - 0.1 * a
		avatarSlot.BackgroundTransparency = 1 - a
		avatarStroke.Transparency = 1 - 0.18 * a
		avatarSlot.ImageTransparency = 1 - a
		nameLabel.TextTransparency = 1 - a
		subLabel.TextTransparency = 1 - 0.8 * a
	end)

	dragArea.MouseEnter:Connect(function()
		push(fx.top, 1)
	end)
	dragArea.MouseLeave:Connect(function()
		push(fx.top, 0)
	end)
	resizer.MouseEnter:Connect(function()
		push(fx.res, 1)
	end)
	resizer.MouseLeave:Connect(function()
		push(fx.res, 0)
	end)

	-------------------------------------------------- Fenster verschieben und Größe ändern
	local winPos, winSize = Vector2.zero, MENU_SIZE

	local function area() -- nutzbare Fläche in Design-Pixeln
		local size = gui.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			size = camera.ViewportSize
		end
		return size / rootScale.Scale
	end

	local function setWindow(pos, size, resizing)
		local a = area()
		local maxW = math.max(100, math.min(MENU_MAX.X, a.X - 2 * EDGE))
		local maxH = math.max(100, math.min(MENU_MAX.Y, a.Y - 2 * EDGE))
		if resizing then -- beim Ziehen am Griff bleibt die obere linke Ecke stehen
			maxW = math.max(100, math.min(maxW, a.X - EDGE - pos.X))
			maxH = math.max(100, math.min(maxH, a.Y - EDGE - pos.Y))
		end
		local w = math.clamp(size.X, math.min(MENU_MIN.X, maxW), maxW)
		local h = math.clamp(size.Y, math.min(MENU_MIN.Y, maxH), maxH)
		local x = math.clamp(pos.X, EDGE, math.max(EDGE, a.X - w - EDGE))
		local y = math.clamp(pos.Y, EDGE, math.max(EDGE, a.Y - h - EDGE))
		winPos, winSize = Vector2.new(x, y), Vector2.new(w, h)
		window.Position = UDim2.fromOffset(x, y)
		window.Size = UDim2.fromOffset(w, h)
		body.Size = UDim2.fromOffset(w, h)
		sizeLabel.Text = string.format("%d x %d", math.floor(w + 0.5), math.floor(h + 0.5))
	end

	local function relayout()
		local view = camera.ViewportSize
		if view.X < 1 or view.Y < 1 then
			view = Vector2.new(1920, 1080)
		end
		local s = math.clamp(math.min(view.X / 1920, view.Y / 1080), MIN_SCALE, 1.5)
		s = math.clamp(s * Settings.uiScale, 0.6, 2.2)
		root.Size = UDim2.fromScale(1 / s, 1 / s)
		rootScale.Scale = s
		setWindow(winPos, winSize)
		if Hud then
			Hud.relayout()
		end
	end
	relayoutRef = relayout
	relayout()
	setWindow((area() - winSize) / 2, winSize) -- Start: in der Mitte
	windowApi.get = function()
		return winPos, winSize
	end
	windowApi.set = setWindow
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)

	local dragMode, dragInput, dragStart, startPos, startSize
	local function beginDrag(mode, input)
		if not isPointer(input) then
			return
		end
		dragMode, dragInput = mode, input
		dragStart = Vector2.new(input.Position.X, input.Position.Y)
		startPos, startSize = winPos, winSize
		push(if mode == "move" then fx.move else fx.resize, 1)
	end
	dragArea.InputBegan:Connect(function(input)
		beginDrag("move", input)
	end)
	resizer.InputBegan:Connect(function(input)
		beginDrag("resize", input)
	end)
	connectTracked(UserInputService.InputChanged, function(input)
		if not dragMode then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseMovement or (kind == Enum.UserInputType.Touch and input == dragInput) then
			local delta = (Vector2.new(input.Position.X, input.Position.Y) - dragStart) / rootScale.Scale
			if dragMode == "move" then
				setWindow(startPos + delta, winSize)
			else
				setWindow(winPos, startSize + delta, true)
			end
		end
	end)
	connectTracked(UserInputService.InputEnded, function(input)
		if dragMode and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
			dragMode, dragInput = nil, nil
			push(fx.move, 0)
			push(fx.resize, 0)
		end
	end)

	-------------------------------------------------- Tab-Wechsel
	local pillY, pillAlpha
	local function paintPill()
		local stretch = if REDUCED then 0 else math.min(16, math.abs(pillY.target - pillY.value) * 0.3)
		pill.Position = UDim2.fromOffset(10, pillY.value + TAB_H / 2)
		pill.Size = UDim2.new(1, -20, 0, TAB_H + stretch)
		pill.BackgroundTransparency = 1 - 0.1 * pillAlpha.value
		accent.Size = UDim2.fromOffset(3, 16 + stretch)
		accent.BackgroundTransparency = 1 - pillAlpha.value
	end
	pillY = spring(0, 14, paintPill, true)
	pillAlpha = spring(0, 10, paintPill)
	paintPill()

	local current
	selectTab = function(i: number)
		if current == i then
			return
		end
		local prev = current
		current = i
		for k, tab in tabs do
			push(tab.sel, if k == i then 1 else 0)
		end
		push(pillY, tabs[i].y, prev == nil)
		push(pillAlpha, 1)
		kick(tabs[i].pop, 1.3)

		headerIndex.Text = string.format("%02d / %02d", i, #MENU_TABS)
		scramble(headerTitle, string.upper(MENU_TABS[i]), 0.35)
		if not REDUCED then
			sweep.Position = UDim2.new(0, -90, 0.5, 0)
			tween(sweep, "sweep", { Position = UDim2.new(1, 0, 0.5, 0) })
		end

		-- Alte Seite gleitet weg, neue kommt aus der Richtung des Tabs
		local dir = if prev and i < prev then -1 else 1
		if prev then
			local old = pages[prev]
			pageVersion[prev] += 1
			local version = pageVersion[prev]
			local t = tween(old, "swap", { GroupTransparency = 1, Position = UDim2.fromOffset(0, PAGE_Y - 14 * dir) })
			t.Completed:Connect(function()
				if pageVersion[prev] == version then
					old.Visible = false
				end
			end)
		end
		local page = pages[i]
		pageVersion[i] += 1
		page.Visible = true
		page.Position = UDim2.fromOffset(0, PAGE_Y + 14 * dir)
		tween(page, "enter", { GroupTransparency = 0, Position = UDim2.fromOffset(0, PAGE_Y) })
	end

	-------------------------------------------------- Schließen (X) und Öffnen (RightShift)
	local isOpen, toggleId = true, 0
	local toggleTweens = {}
	local function play(inst, token, goals)
		local t = tween(inst, token, goals)
		if t then
			table.insert(toggleTweens, t)
		end
		return t
	end
	local function stopToggleTweens()
		for _, t in toggleTweens do
			t:Cancel()
		end
		table.clear(toggleTweens)
	end

	-- Röhrenbildschirm aus: das Fenster fällt zu einer Linie zusammen, die Linie zu einem Punkt
	local function closeMenu()
		if not isOpen then
			return
		end
		isOpen = false
		toggleId += 1
		local id = toggleId
		stopToggleTweens()
		push(closeFx.alpha, 0, true)
		push(closeFx.hover, 0, true)
		push(closeFx.press, 0, true)
		push(fx.alpha, 0)
		if REDUCED then
			veil.Visible = true
			waitTween(play(veil, "swap", { BackgroundTransparency = 0 }))
		else
			for _, tab in tabs do
				push(tab.hover, 0)
				push(tab.alpha, 0) -- gedrehte Icon-Teile werden nicht mit abgeschnitten, darum ausblenden
			end
			mask.ClipsDescendants = true
			bootLine.Size = UDim2.new(1, 0, 0, 2)
			bootLine.BackgroundTransparency = 1
			edgeTop.Position = UDim2.fromScale(0.5, 0)
			edgeBottom.Position = UDim2.fromScale(0.5, 1)
			edgeTop.BackgroundTransparency = EDGE_ON
			edgeBottom.BackgroundTransparency = EDGE_ON
			play(edgeTop, "exit", { Position = UDim2.fromScale(0.5, 0.5) })
			play(edgeBottom, "exit", { Position = UDim2.fromScale(0.5, 0.5) })
			waitTween(play(mask, "exit", { Size = UDim2.new(1, 0, 0, 2) }))
			if id ~= toggleId then
				return
			end
			bootLine.BackgroundTransparency = EDGE_ON
			edgeTop.BackgroundTransparency = 1
			edgeBottom.BackgroundTransparency = 1
			play(mask, "swap", { Size = UDim2.new(0, 0, 0, 2) })
			waitTween(play(bootLine, "swap", { Size = UDim2.fromOffset(0, 2) }))
		end
		if id == toggleId then
			gui.Enabled = false
		end
	end

	-- Wieder an: Linie geht auf, das Fenster öffnet sich daraus, die Tabs gleiten herein
	local function reopenMenu()
		if isOpen then
			return
		end
		isOpen = true
		toggleId += 1
		local id = toggleId
		stopToggleTweens()
		gui.Enabled = true
		push(fx.alpha, 1)
		if REDUCED then
			veil.Visible = true
			veil.BackgroundTransparency = 0
			push(closeFx.alpha, 1, true)
			waitTween(play(veil, "enter", { BackgroundTransparency = 1 }))
			if id == toggleId then
				veil.Visible = false
			end
			return
		end
		mask.ClipsDescendants = true
		mask.Size = UDim2.new(0, 0, 0, 2)
		edgeTop.BackgroundTransparency = 1
		edgeBottom.BackgroundTransparency = 1
		bootLine.BackgroundTransparency = EDGE_ON
		bootLine.Size = UDim2.fromOffset(0, 2)
		play(mask, "fast", { Size = UDim2.new(1, 0, 0, 2) })
		waitTween(play(bootLine, "fast", { Size = UDim2.new(1, 0, 0, 2) }))
		if id ~= toggleId then
			return
		end
		mask.Size = UDim2.new(1, 0, 0, 2)
		scramble(titleLabel, MENU_TITLE, 0.35)
		for i, tab in tabs do
			task.delay((i - 1) * 0.04, function()
				if id == toggleId then
					kick(tab.slide, -16)
					push(tab.alpha, 1)
				end
			end)
		end
		local split = splitEdges("enter", play)
		if split then
			split.Completed:Connect(function()
				fadeEdges(play)
			end)
		end
		waitTween(play(mask, "enter", { Size = UDim2.fromScale(1, 1) }))
		if id == toggleId then
			mask.ClipsDescendants = false
			push(closeFx.alpha, 1)
		end
	end

	closeButton.MouseEnter:Connect(function()
		if UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then
			push(closeFx.hover, 1)
		end
	end)
	closeButton.MouseLeave:Connect(function()
		push(closeFx.hover, 0)
	end)
	closeButton.SelectionGained:Connect(function()
		push(closeFx.hover, 1)
	end)
	closeButton.SelectionLost:Connect(function()
		push(closeFx.hover, 0)
	end)
	closeButton.InputBegan:Connect(function(input)
		if isPointer(input) then
			push(closeFx.press, 1)
		end
	end)
	closeButton.InputEnded:Connect(function(input)
		if isPointer(input) then
			push(closeFx.press, 0)
		end
	end)
	closeButton.Activated:Connect(function()
		task.spawn(closeMenu)
	end)

	-------------------------------------------------- Animation pro Frame
	local startClock = os.clock()
	connectTracked(RunService.RenderStepped, function(dt)
		for s in active do
			s.value = approach(s.value, s.target, s.speed, dt)
			if math.abs(s.value - s.target) < 0.001 then
				s.value = s.target
				active[s] = nil
			end
			s.apply(s.value)
		end
		if not gui.Enabled then
			return -- Menü ist zu: Logo und Platzhalter-Glanz pausieren
		end

		local t = os.clock() - startClock
		local a = fx.alpha.value
		local head = (t * 2.4) % (math.pi * 2)
		for k, d in logoDots do
			local behind = (head - (k - 1) / LOGO_DOTS * math.pi * 2) % (math.pi * 2)
			local glow = if REDUCED then 0.5 else math.max(0, 1 - behind / 2.4)
			d.BackgroundTransparency = 1 - (0.22 + 0.78 * glow) * a
		end
	end)

	-------------------------------------------------- Öffnen
	window.Visible = true
	if REDUCED then
		mask.ClipsDescendants = false
		bootLine.Visible = false
		push(fx.alpha, 1)
		push(closeFx.alpha, 1)
	else
		mask.Size = UDim2.new(0, 0, 0, 2)
		tween(mask, "enter", { Size = UDim2.new(1, 0, 0, 2) })
		waitTween(tween(bootLine, "enter", { Size = UDim2.new(1, 0, 0, 2) }))
		local open = tween(mask, "reveal", { Size = UDim2.fromScale(1, 1) })
		local split = splitEdges("reveal", tween)
		if split then
			split.Completed:Connect(function()
				fadeEdges(tween)
			end)
		end
		push(fx.alpha, 1)
		open.Completed:Connect(function()
			if toggleId == 0 then -- nur, wenn das Menü inzwischen nicht geschlossen wurde
				mask.ClipsDescendants = false -- damit der Rand sichtbar bleibt
				push(closeFx.alpha, 1)
			end
		end)
		task.wait(0.15)
	end

	scramble(titleLabel, MENU_TITLE, 0.5)
	for i, tab in tabs do
		task.delay(if REDUCED then 0 else (i - 1) * 0.04, function()
			if toggleId == 0 then
				push(tab.alpha, 1)
				push(tab.slide, 0)
			end
		end)
	end
	task.delay(if REDUCED then 0 else 0.3, function()
		selectTab(1)
		push(profileAlpha, 1)
	end)

	-- Mit Gamepad: Auswahl startet auf dem ersten Tab
	pcall(function()
		if UserInputService:GetLastInputType().Name:sub(1, 7) == "Gamepad" then
			GuiService.SelectedObject = tabs[1].button
		end
	end)

	-- Menu key hides / shows the menu, panic key unloads everything. High priority + Sink keep the keys
	-- away from the game; while a key is being re-bound the actions let every input through.
	rebindKeys = function()
		if menuKeyValue then
			menuKeyValue.Text = keyDisplayName(Settings.menuKey) .. "  -  hide / show"
		end
		pcall(function()
			ContextActionService:UnbindAction("InfinityMenuToggle")
			ContextActionService:UnbindAction("InfinityPanic")
		end)
		ContextActionService:BindActionAtPriority("InfinityMenuToggle", function(_, inputState)
			if keyCapture.active then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				task.spawn(if isOpen then closeMenu else reopenMenu)
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Settings.menuKey)
		ContextActionService:BindActionAtPriority("InfinityPanic", function(_, inputState)
			if keyCapture.active then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				task.spawn(unloadAll)
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Settings.panicKey)
	end
	rebindKeys()
	if startupHook then
		startupHook()
	end
end

---------------------------------------------------------------- Start
local started, startError = pcall(function()
	runLoadingScreen()
	buildHud()
	buildNotifier()
	local builtVisuals, visualsError = pcall(Visuals.build)
	if not builtVisuals then
		reportError("Visuals", visualsError)
	end
	openMenu()
end)
if not started then
	if sharedEnv then
		sharedEnv.InfinityError = tostring(startError)
	end
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "Infinity",
			Text = "Startup failed: " .. string.sub(tostring(startError), 1, 140),
			Duration = 12,
		})
	end)
	unloadAll()
end
