--!strict
--[[
	Timing Tower — Client Script
	- Zero-latency local sliding & slicing in the player's assigned lane.
	- Teleports the player's avatar onto each newly placed block.
	- Smooth isometric camera tracking + zoom-out on Game Over.
	- Procedural HUD (no external UI assets required).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage:WaitForChild("TimingTowerConfig"))
local remotes = ReplicatedStorage:WaitForChild("TimingTowerRemotes")
local LaneAssigned = remotes:WaitForChild("LaneAssigned") :: RemoteEvent
local ScoreUpdate = remotes:WaitForChild("ScoreUpdate") :: RemoteEvent
local RunFinished = remotes:WaitForChild("RunFinished") :: RemoteEvent

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

type SlabData = {
	part: Part,
	x: number,
	y: number,
	z: number,
	w: number,
	d: number,
	h: number,
	hue: number,
}

-- State
local laneOrigin = Vector3.new(0, 10, 0)
local gameState: "menu" | "playing" | "gameover" = "menu"
local towerFolder: Folder? = nil
local stack: { SlabData } = {}
local activeSlab: {
	part: Part,
	x: number,
	y: number,
	z: number,
	w: number,
	d: number,
	h: number,
	hue: number,
	axis: "x" | "z",
	dir: number,
	speed: number,
	origin: number,
}? = nil

local score = 0
local bestScore = 0
local combo = 0
local maxCombo = 0
local totalPerfects = 0
local baseHue = math.random()
local gameOverCooldown = 0

-- Camera smoothing
local camTargetY = laneOrigin.Y + 4
local camCurrentY = laneOrigin.Y + 4
local camDistance = 38
local camTargetDistance = 38

-- Sound helper (procedural pitch climb using built-in Roblox UI/chime sound)
local soundFolder = Instance.new("Folder")
soundFolder.Name = "TimingTowerSounds"
soundFolder.Parent = workspace

local function playTone(soundId: string, pitch: number, volume: number)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.PlaybackSpeed = pitch
	s.Volume = volume
	s.Parent = soundFolder
	s:Play()
	Debris:AddItem(s, 1.5)
end

local function playPlaceSound()
	playTone("rbxassetid://12221967", 0.95, 0.35)
end

local function playPerfectSound(streak: number)
	local pitch = math.min(2.0, 0.9 + (streak - 1) * 0.085)
	playTone("rbxassetid://4590662766", pitch, 0.45)
end

local function playGameOverSound()
	playTone("rbxassetid://12222058", 0.8, 0.4)
end

-- ============================================================================
-- Procedural UI
-- ============================================================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "TimingTowerHUD"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

-- Live HUD
local hudFrame = Instance.new("Frame")
hudFrame.Name = "HUD"
hudFrame.Size = UDim2.fromScale(1, 1)
hudFrame.BackgroundTransparency = 1
hudFrame.Visible = false
hudFrame.Parent = screenGui

local scoreLabel = Instance.new("TextLabel")
scoreLabel.Size = UDim2.new(0, 240, 0, 90)
scoreLabel.Position = UDim2.new(0.5, -120, 0, 44)
scoreLabel.BackgroundTransparency = 1
scoreLabel.Font = Enum.Font.GothamBlack
scoreLabel.Text = "0"
scoreLabel.TextSize = 68
scoreLabel.TextColor3 = Color3.new(1, 1, 1)
scoreLabel.TextStrokeTransparency = 0.65
scoreLabel.Parent = hudFrame

local comboLabel = Instance.new("TextLabel")
comboLabel.Size = UDim2.new(0, 170, 0, 32)
comboLabel.Position = UDim2.new(0.5, -85, 0, 134)
comboLabel.BackgroundColor3 = Color3.fromRGB(251, 191, 36)
comboLabel.Font = Enum.Font.GothamBlack
comboLabel.Text = "PERFECT x2"
comboLabel.TextSize = 15
comboLabel.TextColor3 = Color3.fromRGB(30, 27, 75)
comboLabel.Visible = false
comboLabel.Parent = hudFrame
addCorner(comboLabel, 16)

local bestPill = Instance.new("TextLabel")
bestPill.Size = UDim2.new(0, 120, 0, 34)
bestPill.Position = UDim2.new(0, 20, 0, 52)
bestPill.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
bestPill.BackgroundTransparency = 0.35
bestPill.Font = Enum.Font.GothamBold
bestPill.Text = "BEST 0"
bestPill.TextSize = 14
bestPill.TextColor3 = Color3.new(1, 1, 1)
bestPill.Parent = hudFrame
addCorner(bestPill, 17)

local popupLabel = Instance.new("TextLabel")
popupLabel.Size = UDim2.new(0, 260, 0, 40)
popupLabel.Position = UDim2.new(0.5, -130, 0.34, 0)
popupLabel.BackgroundTransparency = 1
popupLabel.Font = Enum.Font.GothamBlack
popupLabel.Text = ""
popupLabel.TextSize = 26
popupLabel.TextColor3 = Color3.fromRGB(253, 224, 71)
popupLabel.TextStrokeTransparency = 0.5
popupLabel.TextTransparency = 1
popupLabel.Parent = hudFrame

local function showPopup(text: string, color: Color3)
	popupLabel.Text = text
	popupLabel.TextColor3 = color
	popupLabel.Position = UDim2.new(0.5, -130, 0.36, 0)
	popupLabel.TextTransparency = 0
	TweenService:Create(popupLabel, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, -130, 0.29, 0),
		TextTransparency = 1,
	}):Play()
end

-- Start Menu Card
local menuOverlay = Instance.new("Frame")
menuOverlay.Size = UDim2.fromScale(1, 1)
menuOverlay.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
menuOverlay.BackgroundTransparency = 0.55
menuOverlay.Parent = screenGui

local menuCard = Instance.new("Frame")
menuCard.Size = UDim2.new(0, 320, 0, 280)
menuCard.Position = UDim2.new(0.5, -160, 0.5, -140)
menuCard.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
menuCard.BackgroundTransparency = 0.2
menuCard.Parent = menuOverlay
addCorner(menuCard, 22)

local titleText = Instance.new("TextLabel")
titleText.Size = UDim2.new(1, -24, 0, 96)
titleText.Position = UDim2.new(0, 12, 0, 24)
titleText.BackgroundTransparency = 1
titleText.Font = Enum.Font.GothamBlack
titleText.Text = "TIMING\nTOWER"
titleText.TextSize = 42
titleText.TextColor3 = Color3.new(1, 1, 1)
titleText.Parent = menuCard

local subText = Instance.new("TextLabel")
subText.Size = UDim2.new(1, -32, 0, 44)
subText.Position = UDim2.new(0, 16, 0, 124)
subText.BackgroundTransparency = 1
subText.Font = Enum.Font.Gotham
subText.Text = "Tap, Click, or press Space to stack.\n5 Perfects in a row expands your slab!"
subText.TextWrapped = true
subText.TextSize = 14
subText.TextColor3 = Color3.fromRGB(226, 232, 240)
subText.Parent = menuCard

local playBtn = Instance.new("TextButton")
playBtn.Size = UDim2.new(1, -40, 0, 52)
playBtn.Position = UDim2.new(0, 20, 0, 184)
playBtn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
playBtn.Font = Enum.Font.GothamBlack
playBtn.Text = "PLAY"
playBtn.TextSize = 20
playBtn.TextColor3 = Color3.new(1, 1, 1)
playBtn.Parent = menuCard
addCorner(playBtn, 14)

local menuBestLabel = Instance.new("TextLabel")
menuBestLabel.Size = UDim2.new(1, 0, 0, 26)
menuBestLabel.Position = UDim2.new(0, 0, 0, 244)
menuBestLabel.BackgroundTransparency = 1
menuBestLabel.Font = Enum.Font.GothamBold
menuBestLabel.Text = "Best Height: 0"
menuBestLabel.TextSize = 14
menuBestLabel.TextColor3 = Color3.fromRGB(253, 224, 71)
menuBestLabel.Parent = menuCard

-- Game Over Card
local overOverlay = Instance.new("Frame")
overOverlay.Size = UDim2.fromScale(1, 1)
overOverlay.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
overOverlay.BackgroundTransparency = 0.5
overOverlay.Visible = false
overOverlay.Parent = screenGui

local overCard = Instance.new("Frame")
overCard.Size = UDim2.new(0, 320, 0, 290)
overCard.Position = UDim2.new(0.5, -160, 0.5, -145)
overCard.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
overCard.BackgroundTransparency = 0.18
overCard.Parent = overOverlay
addCorner(overCard, 22)

local overHeader = Instance.new("TextLabel")
overHeader.Size = UDim2.new(1, 0, 0, 28)
overHeader.Position = UDim2.new(0, 0, 0, 22)
overHeader.BackgroundTransparency = 1
overHeader.Font = Enum.Font.GothamBold
overHeader.Text = "TOWER COMPLETE"
overHeader.TextSize = 14
overHeader.TextColor3 = Color3.fromRGB(253, 224, 71)
overHeader.Parent = overCard

local overScore = Instance.new("TextLabel")
overScore.Size = UDim2.new(1, 0, 0, 74)
overScore.Position = UDim2.new(0, 0, 0, 50)
overScore.BackgroundTransparency = 1
overScore.Font = Enum.Font.GothamBlack
overScore.Text = "0"
overScore.TextSize = 64
overScore.TextColor3 = Color3.new(1, 1, 1)
overScore.Parent = overCard

local overStats = Instance.new("TextLabel")
overStats.Size = UDim2.new(1, -24, 0, 52)
overStats.Position = UDim2.new(0, 12, 0, 130)
overStats.BackgroundTransparency = 1
overStats.Font = Enum.Font.GothamBold
overStats.Text = "Best: 0   •   Max Combo: 0   •   Perfects: 0"
overStats.TextWrapped = true
overStats.TextSize = 14
overStats.TextColor3 = Color3.fromRGB(203, 213, 225)
overStats.Parent = overCard

local retryBtn = Instance.new("TextButton")
retryBtn.Size = UDim2.new(1, -40, 0, 52)
retryBtn.Position = UDim2.new(0, 20, 0, 204)
retryBtn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
retryBtn.Font = Enum.Font.GothamBlack
retryBtn.Text = "PLAY AGAIN"
retryBtn.TextSize = 19
retryBtn.TextColor3 = Color3.new(1, 1, 1)
retryBtn.Parent = overCard
addCorner(retryBtn, 14)

-- ============================================================================
-- Tower World Helpers
-- ============================================================================
local function createSlabPart(x: number, y: number, z: number, w: number, h: number, d: number, hue: number, isPedestal: boolean): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = Vector3.new(w, h, d)
	p.Position = Vector3.new(x, y + h * 0.5, z)
	p.Color = if isPedestal then Color3.fromHSV(hue % 1, 0.22, 0.32) else Color3.fromHSV(hue % 1, 0.72, 0.92)
	p.Parent = towerFolder
	return p
end

local function spawnPerfectRipple(x: number, y: number, z: number, w: number, d: number, isGold: boolean)
	local ring = Instance.new("Part")
	ring.Anchored = true
	ring.CanCollide = false
	ring.Material = Enum.Material.Neon
	ring.Color = if isGold then Color3.fromRGB(253, 224, 71) else Color3.new(1, 1, 1)
	ring.Transparency = 0.25
	ring.Size = Vector3.new(w + 0.2, 0.18, d + 0.2)
	ring.Position = Vector3.new(x, y, z)
	ring.Parent = towerFolder

	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(w + 4.5, 0.05, d + 4.5),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.5)
end

local function moveAvatarToSlab(x: number, topY: number, z: number)
	local char = player.Character
	if not char then
		return
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hrp and hrp:IsA("BasePart") then
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(x, topY + 3.2, z)
	end
	if hum then
		hum.Jump = true
	end
end

local function updateHUD()
	scoreLabel.Text = tostring(score)
	bestPill.Text = "BEST " .. tostring(bestScore)
	menuBestLabel.Text = "Best Height: " .. tostring(bestScore)

	if combo >= 2 then
		comboLabel.Text = "PERFECT x" .. tostring(combo)
		comboLabel.Visible = true
	else
		comboLabel.Visible = false
	end

	-- Subtle sky progression as you climb
	local clockHour = 13 + math.min(11, score * 0.25)
	Lighting.ClockTime = clockHour % 24
end

local function resetTower()
	if towerFolder then
		towerFolder:Destroy()
	end
	towerFolder = Instance.new("Folder")
	towerFolder.Name = "TimingTower_" .. player.Name
	towerFolder.Parent = workspace

	stack = {}
	activeSlab = nil
	score = 0
	combo = 0
	maxCombo = 0
	totalPerfects = 0
	baseHue = math.random()

	-- Pedestal + first base slab
	local pedPart = createSlabPart(
		laneOrigin.X,
		laneOrigin.Y - Config.PEDESTAL_HEIGHT,
		laneOrigin.Z,
		Config.BASE_SIZE,
		Config.PEDESTAL_HEIGHT,
		Config.BASE_SIZE,
		baseHue,
		true
	)
	table.insert(stack, {
		part = pedPart,
		x = laneOrigin.X,
		y = laneOrigin.Y - Config.PEDESTAL_HEIGHT,
		z = laneOrigin.Z,
		w = Config.BASE_SIZE,
		d = Config.BASE_SIZE,
		h = Config.PEDESTAL_HEIGHT,
		hue = baseHue,
	})

	local basePart = createSlabPart(
		laneOrigin.X,
		laneOrigin.Y,
		laneOrigin.Z,
		Config.BASE_SIZE,
		Config.BLOCK_HEIGHT,
		Config.BASE_SIZE,
		baseHue,
		false
	)
	table.insert(stack, {
		part = basePart,
		x = laneOrigin.X,
		y = laneOrigin.Y,
		z = laneOrigin.Z,
		w = Config.BASE_SIZE,
		d = Config.BASE_SIZE,
		h = Config.BLOCK_HEIGHT,
		hue = baseHue,
	})

	camTargetY = laneOrigin.Y + 4
	camCurrentY = camTargetY
	camTargetDistance = 38
	camDistance = 38

	moveAvatarToSlab(laneOrigin.X, laneOrigin.Y + Config.BLOCK_HEIGHT, laneOrigin.Z)
	updateHUD()
end

local function spawnNextSlab()
	local prev = stack[#stack]
	local level = #stack - 1
	local axis: "x" | "z" = if level % 2 == 1 then "x" else "z"
	local dir = if math.random() < 0.5 then 1 else -1
	local speed = math.min(Config.MAX_SPEED, Config.BASE_SPEED + level * Config.SPEED_PER_LEVEL)
	local hue = (baseHue + level * Config.HUE_STEP) % 1

	local startX = if axis == "x" then prev.x - dir * Config.SWING_DISTANCE else prev.x
	local startZ = if axis == "z" then prev.z - dir * Config.SWING_DISTANCE else prev.z
	local y = prev.y + prev.h

	local part = createSlabPart(startX, y, startZ, prev.w, Config.BLOCK_HEIGHT, prev.d, hue, false)

	activeSlab = {
		part = part,
		x = startX,
		y = y,
		z = startZ,
		w = prev.w,
		d = prev.d,
		h = Config.BLOCK_HEIGHT,
		hue = hue,
		axis = axis,
		dir = dir,
		speed = speed,
		origin = if axis == "x" then prev.x else prev.z,
	}

	camTargetY = y + 3
end

local function startGame()
	resetTower()
	spawnNextSlab()
	gameState = "playing"
	menuOverlay.Visible = false
	overOverlay.Visible = false
	hudFrame.Visible = true
	ScoreUpdate:FireServer(0)
end

local function triggerGameOver()
	gameState = "gameover"
	gameOverCooldown = 0.35
	activeSlab = nil
	playGameOverSound()

	if score > bestScore then
		bestScore = score
	end
	RunFinished:FireServer(score)

	-- Zoom out to admire the tower
	local towerHeight = math.max(1, #stack - 1) * Config.BLOCK_HEIGHT
	camTargetY = laneOrigin.Y + towerHeight * 0.48
	camTargetDistance = math.clamp(36 + towerHeight * 0.75, 38, 120)

	overScore.Text = tostring(score)
	overStats.Text = string.format("Best: %d   •   Max Combo: %d   •   Perfects: %d", bestScore, maxCombo, totalPerfects)
	hudFrame.Visible = false
	overOverlay.Visible = true
	updateHUD()
end

local function spawnFallingDebris(x: number, y: number, z: number, w: number, h: number, d: number, hue: number, pushVec: Vector3)
	local cut = createSlabPart(x, y, z, w, h, d, hue, false)
	cut.Anchored = false
	cut.CanCollide = false
	cut.AssemblyLinearVelocity = pushVec
	cut.AssemblyAngularVelocity = Vector3.new(math.random(-3, 3), math.random(-2, 2), math.random(-3, 3))
	Debris:AddItem(cut, 2.5)
end

local function dropActiveSlab()
	if gameState ~= "playing" or not activeSlab then
		return
	end

	local prev = stack[#stack]
	local curr = activeSlab
	local axis = curr.axis

	local delta = if axis == "x" then (curr.x - prev.x) else (curr.z - prev.z)
	local absDelta = math.abs(delta)
	local prevSpan = if axis == "x" then prev.w else prev.d

	-- Perfect drop
	if absDelta <= Config.PERFECT_TOLERANCE then
		if axis == "x" then
			curr.x = prev.x
		else
			curr.z = prev.z
		end

		combo += 1
		totalPerfects += 1
		if combo > maxCombo then
			maxCombo = combo
		end

		local expanded = false
		if combo % Config.COMBO_GROW_EVERY == 0 then
			local nextW = math.min(Config.BASE_SIZE, curr.w + Config.COMBO_GROW_AMOUNT)
			local nextD = math.min(Config.BASE_SIZE, curr.d + Config.COMBO_GROW_AMOUNT)
			if nextW > curr.w + 0.05 or nextD > curr.d + 0.05 then
				curr.w = nextW
				curr.d = nextD
				expanded = true
			end
		end

		curr.part.Size = Vector3.new(curr.w, curr.h, curr.d)
		curr.part.Position = Vector3.new(curr.x, curr.y + curr.h * 0.5, curr.z)

		table.insert(stack, {
			part = curr.part,
			x = curr.x,
			y = curr.y,
			z = curr.z,
			w = curr.w,
			d = curr.d,
			h = curr.h,
			hue = curr.hue,
		})

		spawnPerfectRipple(curr.x, curr.y + curr.h, curr.z, curr.w, curr.d, expanded or combo >= 3)
		playPerfectSound(combo)
		showPopup(
			if expanded then "EXPANDED!" elseif combo >= 2 then ("PERFECT x" .. tostring(combo)) else "PERFECT!",
			if expanded then Color3.fromRGB(253, 224, 71) else Color3.new(1, 1, 1)
		)

		moveAvatarToSlab(curr.x, curr.y + curr.h, curr.z)
		score += 1
		if score > bestScore then
			bestScore = score
		end
		ScoreUpdate:FireServer(score)
		updateHUD()
		spawnNextSlab()
		return
	end

	-- Overlap check
	local overlap = prevSpan - absDelta
	if overlap <= Config.MIN_SLAB_SIZE then
		local sign = if delta >= 0 then 1 else -1
		local push = if axis == "x" then Vector3.new(sign * 6, 2, 0) else Vector3.new(0, 2, sign * 6)
		curr.part:Destroy()
		spawnFallingDebris(curr.x, curr.y, curr.z, curr.w, curr.h, curr.d, curr.hue, push)
		triggerGameOver()
		return
	end

	-- Slice overhang
	local sign = if delta >= 0 then 1 else -1
	local keepCenter = (if axis == "x" then prev.x else prev.z) + delta * 0.5
	local cutSize = absDelta
	local cutCenter = keepCenter + sign * (overlap * 0.5 + cutSize * 0.5)

	local placedX = if axis == "x" then keepCenter else curr.x
	local placedZ = if axis == "z" then keepCenter else curr.z
	local placedW = if axis == "x" then overlap else curr.w
	local placedD = if axis == "z" then overlap else curr.d

	curr.part.Size = Vector3.new(placedW, curr.h, placedD)
	curr.part.Position = Vector3.new(placedX, curr.y + curr.h * 0.5, placedZ)

	table.insert(stack, {
		part = curr.part,
		x = placedX,
		y = curr.y,
		z = placedZ,
		w = placedW,
		d = placedD,
		h = curr.h,
		hue = curr.hue,
	})

	local cutX = if axis == "x" then cutCenter else curr.x
	local cutZ = if axis == "z" then cutCenter else curr.z
	local cutW = if axis == "x" then cutSize else curr.w
	local cutD = if axis == "z" then cutSize else curr.d
	local push = if axis == "x" then Vector3.new(sign * 6, 1, 0) else Vector3.new(0, 1, sign * 6)
	spawnFallingDebris(cutX, curr.y, cutZ, cutW, curr.h, cutD, curr.hue, push)

	combo = 0
	playPlaceSound()
	moveAvatarToSlab(placedX, curr.y + curr.h, placedZ)
	score += 1
	if score > bestScore then
		bestScore = score
	end
	ScoreUpdate:FireServer(score)
	updateHUD()
	spawnNextSlab()
end

-- ============================================================================
-- Input & Render Loop
-- ============================================================================
playBtn.MouseButton1Click:Connect(startGame)
retryBtn.MouseButton1Click:Connect(startGame)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	local isTrigger = input.KeyCode == Enum.KeyCode.Space
		or input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch

	if not isTrigger then
		return
	end

	if gameState == "playing" then
		dropActiveSlab()
	elseif gameState == "gameover" and gameOverCooldown <= 0 then
		startGame()
	end
end)

RunService.RenderStepped:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.05)

	if gameOverCooldown > 0 then
		gameOverCooldown = math.max(0, gameOverCooldown - clampedDt)
	end

	-- Move active slab
	if gameState == "playing" and activeSlab then
		local curr = activeSlab
		if curr.axis == "x" then
			curr.x += curr.dir * curr.speed * clampedDt
			local offset = curr.x - curr.origin
			if offset > Config.SWING_DISTANCE then
				curr.x = curr.origin + Config.SWING_DISTANCE
				curr.dir = -1
			elseif offset < -Config.SWING_DISTANCE then
				curr.x = curr.origin - Config.SWING_DISTANCE
				curr.dir = 1
			end
		else
			curr.z += curr.dir * curr.speed * clampedDt
			local offset = curr.z - curr.origin
			if offset > Config.SWING_DISTANCE then
				curr.z = curr.origin + Config.SWING_DISTANCE
				curr.dir = -1
			elseif offset < -Config.SWING_DISTANCE then
				curr.z = curr.origin - Config.SWING_DISTANCE
				curr.dir = 1
			end
		end
		curr.part.Position = Vector3.new(curr.x, curr.y + curr.h * 0.5, curr.z)
	end

	-- Isometric angled camera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		local alpha = 1 - math.exp(-7 * clampedDt)
		camCurrentY += (camTargetY - camCurrentY) * alpha
		camDistance += (camTargetDistance - camDistance) * (1 - math.exp(-5 * clampedDt))

		local focus = Vector3.new(laneOrigin.X, camCurrentY, laneOrigin.Z)
		local offset = Vector3.new(1, 0.85, 1).Unit * camDistance
		camera.CFrame = CFrame.lookAt(focus + offset, focus)
	end
end)

-- Receive assigned lane from server
LaneAssigned.OnClientEvent:Connect(function(origin: Vector3, savedBest: number)
	laneOrigin = origin
	bestScore = savedBest or 0
	resetTower()
end)

-- Fallback init if testing client solo before server event arrives
task.delay(0.5, function()
	if #stack == 0 then
		resetTower()
	end
end)
