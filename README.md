# Timing Tower (Sky Stack)

A fast, one-button isometric stacking game built for both **YouTube Playables (HTML5)** and **Roblox (Luau)**.

## Project Structure

- [`youtube/`](./youtube/) — Self-contained HTML5 Canvas + Web Audio game integrated with the YouTube Playables SDK (`ytgame`). Ready to run in any browser or zip for YouTube Playables submission.
- [`roblox/`](./roblox/) — Complete Roblox Studio / Rojo Luau project with per-player tower pads, avatar jumping onto stacked blocks, ascending pitch combo chimes, procedural HUD, `leaderstats`, and `DataStoreService` high-score persistence.

## Shared Core Mechanics

Both versions share the same core rules and feel:

| Mechanic | Value / Behavior |
|---|---|
| **Input** | Tap / Click / `Space` |
| **Axis Alternation** | Moving slabs alternate between X and Z axes each floor |
| **Perfect Drop** | Misalignment within tolerance snaps cleanly, increments combo, plays an ascending musical chime, and spawns a glow ring |
| **Combo Recovery** | Every **5** consecutive perfect drops slightly expands the slab back toward its starting size |
| **Overhang Slicing** | Misaligned portions slice off and tumble away with gravity |
| **Difficulty Curve** | Slide speed ramps smoothly with height up to a fair cap |
| **Atmosphere** | Block hues cycle smoothly; sky transitions from day to sunset to space as you climb |
