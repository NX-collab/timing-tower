--!strict
--[[
	Timing Tower — Server Script
	- Assigns each player a dedicated tower lane so multiple players can stack side-by-side.
	- Manages leaderstats (Score, Best) and DataStore persistence.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local Config = require(ReplicatedStorage:WaitForChild("TimingTowerConfig"))

-- Create RemoteEvents container
local remotesFolder = ReplicatedStorage:FindFirstChild("TimingTowerRemotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "TimingTowerRemotes"
	remotesFolder.Parent = ReplicatedStorage
end

local function ensureRemote(name: string): RemoteEvent
	local existing = remotesFolder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = remotesFolder
	return remote
end

local LaneAssigned = ensureRemote("LaneAssigned")
local ScoreUpdate = ensureRemote("ScoreUpdate")
local RunFinished = ensureRemote("RunFinished")

-- Safe DataStore handle (works even if Studio API access is disabled)
local bestStore: DataStore? = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore("TimingTower_Best_v1")
	end)
	if ok then
		bestStore = store
	end
end

local occupiedLanes: { [number]: Player } = {}
local playerLanes: { [Player]: number } = {}
local lastScoreTime: { [Player]: number } = {}

local function allocateLane(player: Player): number
	local index = 0
	while occupiedLanes[index] ~= nil do
		index += 1
	end
	occupiedLanes[index] = player
	playerLanes[player] = index
	return index
end

local function laneOriginFromIndex(index: number): Vector3
	return Vector3.new(index * Config.LANE_SPACING, 10, 0)
end

local function loadBest(userId: number): number
	if not bestStore then
		return 0
	end
	local ok, result = pcall(function()
		return bestStore:GetAsync("u_" .. tostring(userId))
	end)
	if ok and type(result) == "number" then
		return math.max(0, math.floor(result))
	end
	return 0
end

local function saveBest(userId: number, value: number)
	if not bestStore then
		return
	end
	pcall(function()
		bestStore:UpdateAsync("u_" .. tostring(userId), function(oldVal)
			local prev = if type(oldVal) == "number" then oldVal else 0
			return math.max(prev, math.floor(value))
		end)
	end)
end

local function onPlayerAdded(player: Player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player

	local scoreVal = Instance.new("IntValue")
	scoreVal.Name = "Score"
	scoreVal.Value = 0
	scoreVal.Parent = leaderstats

	local bestVal = Instance.new("IntValue")
	bestVal.Name = "Best"
	bestVal.Value = loadBest(player.UserId)
	bestVal.Parent = leaderstats

	local laneIndex = allocateLane(player)
	local origin = laneOriginFromIndex(laneIndex)

	-- Send assigned lane & best score once client connects
	task.defer(function()
		if player.Parent then
			LaneAssigned:FireClient(player, origin, bestVal.Value)
		end
	end)
end

local function onPlayerRemoving(player: Player)
	local laneIndex = playerLanes[player]
	if laneIndex ~= nil then
		occupiedLanes[laneIndex] = nil
		playerLanes[player] = nil
	end
	lastScoreTime[player] = nil

	local leaderstats = player:FindFirstChild("leaderstats")
	local bestVal = leaderstats and leaderstats:FindFirstChild("Best")
	if bestVal and bestVal:IsA("IntValue") and bestVal.Value > 0 then
		saveBest(player.UserId, bestVal.Value)
	end
end

ScoreUpdate.OnServerEvent:Connect(function(player: Player, newScore: any)
	if type(newScore) ~= "number" or newScore ~= newScore then
		return
	end
	local cleanScore = math.clamp(math.floor(newScore), 0, 5000)

	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return
	end
	local scoreVal = leaderstats:FindFirstChild("Score")
	local bestVal = leaderstats:FindFirstChild("Best")
	if not (scoreVal and scoreVal:IsA("IntValue") and bestVal and bestVal:IsA("IntValue")) then
		return
	end

	-- Basic rate/jump validation
	local now = os.clock()
	if cleanScore > scoreVal.Value then
		if cleanScore - scoreVal.Value > 2 then
			return
		end
		if lastScoreTime[player] and (now - lastScoreTime[player]) < 0.08 then
			return
		end
		lastScoreTime[player] = now
	end

	scoreVal.Value = cleanScore
	if cleanScore > bestVal.Value then
		bestVal.Value = cleanScore
	end
end)

RunFinished.OnServerEvent:Connect(function(player: Player, finalScore: any)
	if type(finalScore) ~= "number" or finalScore ~= finalScore then
		return
	end
	local cleanScore = math.clamp(math.floor(finalScore), 0, 5000)
	local leaderstats = player:FindFirstChild("leaderstats")
	local bestVal = leaderstats and leaderstats:FindFirstChild("Best")
	if bestVal and bestVal:IsA("IntValue") then
		if cleanScore > bestVal.Value then
			bestVal.Value = cleanScore
		end
		if bestVal.Value > 0 then
			saveBest(player.UserId, bestVal.Value)
		end
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		local leaderstats = player:FindFirstChild("leaderstats")
		local bestVal = leaderstats and leaderstats:FindFirstChild("Best")
		if bestVal and bestVal:IsA("IntValue") and bestVal.Value > 0 then
			saveBest(player.UserId, bestVal.Value)
		end
	end
end)
