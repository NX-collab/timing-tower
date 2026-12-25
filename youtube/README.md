# Timing Tower — YouTube Playables Version

Self-contained HTML5 Canvas + Web Audio game integrated with the **YouTube Playables SDK (`ytgame`)**.

## Files

- `index.html` — Entry point with YouTube Playables SDK script tag and responsive HUD/overlays.
- `style.css` — Full-viewport mobile + desktop styling.
- `game.js` — Isometric 3D-projected Canvas renderer, slicing physics, combo recovery, and camera tracking.
- `audio.js` — Procedural Web Audio API synthesizer (zero external audio files).
- `yt-sdk.js` — Safe wrapper for `window.ytgame` (`firstFrameReady`, `gameReady`, `sendScore`, `saveData`/`loadData`, `onPause`/`onResume`, `onAudioEnabledChange`) with `localStorage` fallback.

## Run Locally

Serve this folder with any static HTTP server (required for ES modules):

```bash
cd youtube
python3 -m http.server 8080
```

Then open `http://localhost:8080` in your browser.

## Package for YouTube Playables

1. Ensure `index.html` is at the **root** of the archive:
   ```bash
   cd youtube
   zip -r ../timing-tower-youtube.zip index.html style.css game.js audio.js yt-sdk.js
   ```
2. Test with the official **YouTube Playables Test Suite** (verify `firstFrameReady`, `gameReady`, pause/resume, mute toggle, and score submission).
3. Upload the `.zip` package through your YouTube Playables partner/developer portal.
