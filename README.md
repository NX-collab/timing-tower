# Timing Tower (Sky Stack)

![Timing Tower Key Art](./assets/thumbnail-16x9.jpg)

[![Play Live Preview](https://img.shields.io/badge/Play_Live-GitHub_Pages-22c55e?style=for-the-badge&logo=youtube&logoColor=white)](https://nx-collab.github.io/timing-tower/)
[![Play on Roblox](https://img.shields.io/badge/Play_on-Roblox-000000?style=for-the-badge&logo=roblox&logoColor=white)](https://www.roblox.com/games/99283550639120)
[![MVP Milestone](https://img.shields.io/github/milestones/progress-percent/NX-collab/timing-tower/1?style=for-the-badge&label=MVP%20Progress&color=7c3aed)](https://github.com/NX-collab/timing-tower/milestone/1)
[![Build Artifacts](https://github.com/NX-collab/timing-tower/actions/workflows/build-artifacts.yml/badge.svg)](https://github.com/NX-collab/timing-tower/actions/workflows/build-artifacts.yml)
[![Deploy Pages](https://github.com/NX-collab/timing-tower/actions/workflows/pages.yml/badge.svg)](https://github.com/NX-collab/timing-tower/actions/workflows/pages.yml)

A fast, one-button isometric stacking game built for both **YouTube Playables (HTML5)** and **Roblox (Luau)**.

---

## MVP Launch Tracker

> **MVP Goal:** Publish **Timing Tower** publicly so anyone can play on both **YouTube Playables** and **Roblox**.
> Track live progress bar in **[Milestone: MVP Public Launch](https://github.com/NX-collab/timing-tower/milestone/1)**.

```mermaid
flowchart LR
    classDef done fill:#16a34a,stroke:#15803d,color:#ffffff,font-weight:bold
    classDef next fill:#d97706,stroke:#b45309,color:#ffffff,font-weight:bold
    classDef todo fill:#334155,stroke:#475569,color:#e2e8f0

    subgraph YT["YouTube Playables Track"]
        direction LR
        Y1["✅ HTML5 + SDK Built"]:::done --> Y2["✅ Local Test Passed"]:::done --> Y3["✅ Live Pages + ZIP Ready"]:::done --> Y4["🟡 Playables-Compliant ✅ · Waiting on Google Access"]:::next --> Y5["⬜ Portal Review & Publish"]:::todo
    end

    subgraph RBX["Roblox Track"]
        direction LR
        R1["✅ Luau Core Built"]:::done --> R2["✅ Rojo .rbxlx Built"]:::done --> R3["✅ Studio Playtest Passed"]:::done --> R4["✅ Published (Playtesters) + iPhone Tested"]:::done --> R5["✅ PUBLIC on Roblox (Web & Mobile)"]:::done
    end
```

### Status Breakdown

| Track | Milestone Step | Status | Tracking Issue |
|---|---|---|---|
| **YouTube** | HTML5 game + SDK + Local playtest + Live HTTPS preview | ✅ Done | [#5](https://github.com/NX-collab/timing-tower/issues/5) |
| **Roblox** | Luau core (multiplayer lanes, DataStore, HUD) + Rojo `.rbxlx` + Local playtest | ✅ Done | [#6](https://github.com/NX-collab/timing-tower/issues/6) |
| **Both** | Automated CI builds (`timing-tower-youtube.zip` & `TimingTower.rbxlx`) | ✅ Done | [#4](https://github.com/NX-collab/timing-tower/issues/4) |
| **Both** | Storefront art (`1:1`, `16:9`, `9:16`) — approved | ✅ Done | [#3](https://github.com/NX-collab/timing-tower/issues/3) |
| **YouTube** | Portal onboarding submitted — waiting on YouTube Playables review | 🟡 Waiting on Review | [#1](https://github.com/NX-collab/timing-tower/issues/1) |
| **Roblox** | 🎉 **Public** on Roblox (web + mobile) since Dec 28, 2026 — https://www.roblox.com/games/99283550639120 | ✅ Done | [#2](https://github.com/NX-collab/timing-tower/issues/2) |

### Quick Links
- **Roblox Game:** https://www.roblox.com/games/99283550639120 — 🎉 **Public**
- **Playable Web Link (for YouTube form & testing):** https://nx-collab.github.io/timing-tower/
- **Download Latest Built ZIP & `.rbxlx`:** [GitHub Actions → Build Release Artifacts](https://github.com/NX-collab/timing-tower/actions/workflows/build-artifacts.yml)
- **Roblox Creator Hub (manage game):** https://create.roblox.com/dashboard/creations/experiences/10795286578/overview
- **Visual Milestone Progress Bar:** [MVP: Public Launch (YouTube + Roblox)](https://github.com/NX-collab/timing-tower/milestone/1)

---

## Project Structure

- [`youtube/`](./youtube/) — Self-contained HTML5 Canvas + Web Audio game integrated with the YouTube Playables SDK (`ytgame`).
- [`roblox/`](./roblox/) — Complete Roblox Studio / Rojo Luau project with per-player tower pads, avatar climbing, `leaderstats`, and `DataStoreService`.
- [`assets/`](./assets/) — Storefront icon (`icon-1x1.jpg`), landscape thumbnail (`thumbnail-16x9.jpg`), and portrait cover (`cover-9x16.jpg`).

## Shared Core Mechanics

| Mechanic | Value / Behavior |
|---|---|
| **Input** | Tap / Click / `Space` |
| **Axis Alternation** | Moving slabs alternate between X and Z axes each floor |
| **Perfect Drop** | Misalignment within tolerance snaps cleanly, increments combo, plays an ascending musical chime, and spawns a glow ring |
| **Combo Recovery** | Every **5** consecutive perfect drops slightly expands the slab back toward its starting size |
| **Overhang Slicing** | Misaligned portions slice off and tumble away with gravity |
| **Difficulty Curve** | Slide speed ramps smoothly with height up to a fair cap |
| **Atmosphere** | Block hues cycle smoothly; sky transitions from day to sunset to space as you climb |
