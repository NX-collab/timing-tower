# Timing Tower — Roblox Version

Complete Luau project ready for **Roblox Studio** (via Rojo or manual copy-paste).

## Features
- **Zero-latency stacking:** Moving slab runs locally on `RenderStepped` for crisp timing regardless of ping.
- **Avatar climbing:** Your Roblox avatar hops onto each newly stacked block as your tower rises.
- **Multiplayer lanes:** Each player in the server gets their own tower pad spaced 60 studs apart.
- **Leaderboards & Persistence:** Server manages `leaderstats` (`Score`, `Best`) and saves personal bests via `DataStoreService`.
- **Zero external UI assets:** Procedural HUD works on desktop, tablet, and mobile out of the box.

## Option A: Build / Sync with Rojo (Recommended)

1. Install [Rojo](https://rojo.space/) and the Rojo Roblox Studio plugin.
2. From this `roblox/` directory, build a place file or live-sync:
   ```bash
   cd roblox
   rojo build -o TimingTower.rbxlx
   # OR live-sync into an open Roblox Studio place:
   rojo serve
   ```
3. Open `TimingTower.rbxlx` in Roblox Studio and press **Play (F5)**.

## Option B: Manual Setup in Roblox Studio (No Rojo)

1. Create a new **Baseplate** place in Roblox Studio (you can delete the default Baseplate for a floating-sky look).
2. Create a **ModuleScript** in `ReplicatedStorage` named `TimingTowerConfig` and paste [`src/shared/Config.luau`](src/shared/Config.luau).
3. Create a **Script** in `ServerScriptService` named `TowerServer` and paste [`src/server/TowerServer.server.luau`](src/server/TowerServer.server.luau).
4. Create a **LocalScript** in `StarterPlayer -> StarterPlayerScripts` named `TowerClient` and paste [`src/client/TowerClient.client.luau`](src/client/TowerClient.client.luau).
5. Press **Play (F5)** to test!

## Publishing to Roblox

1. In Roblox Studio: **File → Publish to Roblox...**
2. Enable **Game Settings → Security → Enable Studio Access to API Services** so `DataStoreService` high scores persist.
3. Upload a game icon + thumbnail and set **Permissions → Public**.
