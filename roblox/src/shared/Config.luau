--!strict
--[[
	Timing Tower — Shared Configuration
	Kept in sync with youtube/game.js (scaled 2x into Roblox studs for avatars).
]]

local Config = {
	BASE_SIZE = 12,          -- Base slab width & depth in studs
	BLOCK_HEIGHT = 2,        -- Height of each stacked slab
	PEDESTAL_HEIGHT = 12,    -- Tall base pedestal
	SWING_DISTANCE = 15,     -- Max travel distance from tower center
	BASE_SPEED = 13.5,       -- Starting slide speed (studs/sec)
	SPEED_PER_LEVEL = 0.36,  -- Speed ramp per floor
	MAX_SPEED = 31,          -- Maximum slide speed
	PERFECT_TOLERANCE = 0.56,-- Max misalignment (studs) for a Perfect drop
	COMBO_GROW_EVERY = 5,    -- Expand slab every N consecutive perfects
	COMBO_GROW_AMOUNT = 0.9, -- Studs restored on combo expansion
	MIN_SLAB_SIZE = 0.4,     -- Minimum surviving slab width/depth
	HUE_STEP = 11 / 360,     -- HSV hue shift per floor
	LANE_SPACING = 60,       -- Distance between player towers in multiplayer
}

return Config
