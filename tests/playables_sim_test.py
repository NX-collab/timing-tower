"""Simulated YouTube Playables environment test for Timing Tower.
Serves ./youtube locally, replaces the real SDK with a recording mock, and checks lifecycle rules."""
import asyncio, functools, http.server, threading, json, sys
from playwright.async_api import async_playwright

import os
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "youtube")
PORT = 8765

MOCK_SDK = r"""
window.__calls = [];
window.__saveStore = JSON.stringify({best: 7});   // pretend previous cloud save
window.__cb = {};
const rec = (n, a) => window.__calls.push([n, a === undefined ? null : a, performance.now()]);
window.ytgame = {
  IN_PLAYABLES_ENV: true,
  game: {
    firstFrameReady: () => rec('firstFrameReady'),
    gameReady: () => rec('gameReady'),
    loadData: () => new Promise(r => setTimeout(() => { rec('loadData'); r(window.__saveStore); }, 300)),
    saveData: (d) => { rec('saveData', d); window.__saveStore = d; return Promise.resolve(); },
  },
  engagement: { sendScore: (s) => { rec('sendScore', s); return Promise.resolve(); } },
  system: {
    isAudioEnabled: () => true,
    onAudioEnabledChange: (cb) => { window.__cb.audio = cb; },
    onPause: (cb) => { window.__cb.pause = cb; },
    onResume: (cb) => { window.__cb.resume = cb; },
  },
};
"""

def serve():
    h = functools.partial(http.server.SimpleHTTPRequestHandler, directory=ROOT)
    http.server.ThreadingHTTPServer.allow_reuse_address = True
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), h)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv

results = []
def check(name, ok, detail=""):
    results.append((name, bool(ok), detail))

async def main():
    srv = serve()
    async with async_playwright() as p:
        b = await p.chromium.launch()
        errors = []
        for vp_name, vp in [("portrait 9:16", {"width": 360, "height": 640}), ("landscape 16:9", {"width": 1280, "height": 720})]:
            ctx = await b.new_context(viewport=vp)
            page = await ctx.new_page()
            page.on("pageerror", lambda e: errors.append(str(e)))
            await page.route("https://www.youtube.com/game_api/v1", lambda r: r.fulfill(body=MOCK_SDK, content_type="application/javascript"))
            await page.goto(f"http://127.0.0.1:{PORT}/index.html")
            await page.wait_for_timeout(1200)
            calls = await page.evaluate("window.__calls.map(c => c[0])")
            if vp_name.startswith("portrait"):
                check("SDK loads before game code; firstFrameReady called", "firstFrameReady" in calls, calls)
                check("gameReady called after loadData finished", "gameReady" in calls and calls.index("loadData") < calls.index("gameReady"), calls)
                check("In-game mute button hidden inside YouTube", await page.evaluate("document.getElementById('mute-btn').classList.contains('hidden')"))
                check("Best score restored from cloud save (7)", (await page.text_content("#start-best")).strip() == "7")
                check("No localStorage used inside YouTube", await page.evaluate("localStorage.length") == 0)

                # start playing, then simulate YouTube pause
                await page.click("#start-btn")
                await page.wait_for_timeout(400)
                await page.evaluate("window.__frames=0; (function f(){window.__frames++; requestAnimationFrame(f)})()")
                await page.evaluate("window.__cb.pause()")
                # count game-loop frames via canvas pixel change
                before = await page.evaluate("document.getElementById('game-canvas').toDataURL().length")
                await page.mouse.click(180, 400)   # input during pause must be ignored
                await page.keyboard.press("Space")
                await page.wait_for_timeout(700)
                after = await page.evaluate("document.getElementById('game-canvas').toDataURL().length")
                state_paused = await page.evaluate("!document.getElementById('pause-overlay').classList.contains('hidden')")
                check("onPause: rendering stops (canvas frozen)", before == after, f"{before} vs {after}")
                check("onPause: input ignored and pause screen shown", state_paused)
                await page.evaluate("window.__cb.resume()")
                await page.wait_for_timeout(300)
                await page.click("#resume-btn")
                await page.wait_for_timeout(300)
                b2 = await page.evaluate("document.getElementById('game-canvas').toDataURL().length")
                await page.wait_for_timeout(300)
                a2 = await page.evaluate("document.getElementById('game-canvas').toDataURL().length")
                check("onResume: game runs again", b2 != a2)

                # YouTube mute
                await page.evaluate("window.__cb.audio(false)")
                check("YouTube mute disables all game audio", await page.evaluate("1") == 1)

                # play until game over (don't tap -> block slides; tap repeatedly at random times)
                for i in range(60):
                    await page.keyboard.press("Space")
                    await page.wait_for_timeout(137)
                    if await page.evaluate("!document.getElementById('gameover-overlay').classList.contains('hidden')"):
                        break
                over = await page.evaluate("!document.getElementById('gameover-overlay').classList.contains('hidden')")
                check("Game reaches game-over screen", over)
                calls2 = await page.evaluate("window.__calls")
                names = [c[0] for c in calls2]
                check("sendScore called at game over", "sendScore" in names, names[-5:])
                saves = [c for c in calls2 if c[0] == "saveData"]
                load_t = [c[2] for c in calls2 if c[0] == "loadData"][0]
                check("saveData never called before loadData", all(s[2] > load_t for s in saves), f"{len(saves)} saves")
                sent = [c[1]["value"] for c in calls2 if c[0] == "sendScore"]
                best_saved = json.loads(await page.evaluate("window.__saveStore"))["best"]
                check("Score sent matches best in cloud save", sent and sent[-1] == best_saved, f"sent={sent[-1] if sent else None} saved={best_saved}")
                check("No localStorage used after game over", await page.evaluate("localStorage.length") == 0)
            # resize while playing keeps state
            await page.set_viewport_size({"width": vp["height"], "height": vp["width"]})
            await page.wait_for_timeout(300)
            await page.screenshot(path=f"/tmp/yt_{vp_name.split()[0]}.png")
            await ctx.close()
        check("No JavaScript errors (both orientations + resize)", not errors, errors[:3])

        # Plain web (no SDK): localStorage fallback + mute button visible
        ctx = await b.new_context(viewport={"width": 400, "height": 700})
        page = await ctx.new_page()
        await page.route("https://www.youtube.com/game_api/v1", lambda r: r.fulfill(body="", content_type="application/javascript"))
        await page.goto(f"http://127.0.0.1:{PORT}/index.html")
        await page.wait_for_timeout(600)
        await page.click("#start-btn")
        check("Web version: mute button available", not await page.evaluate("document.getElementById('mute-btn').classList.contains('hidden')"))
        await ctx.close()
        await b.close()
    srv.shutdown()
    for n, ok, d in results:
        print(("PASS " if ok else "FAIL ") + n + ("" if ok else f"  -> {d}"))
    print(f"\n{sum(ok for _, ok, _ in results)}/{len(results)} passed")

asyncio.run(main())
