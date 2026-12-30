import { ytBridge } from "./yt-sdk.js";
import { sfx } from "./audio.js";

/**
 * Shared game tuning constants (kept in sync with roblox/src/shared/Config.luau)
 */
const CONFIG = {
  BASE_SIZE: 6.0,
  BLOCK_HEIGHT: 1.0,
  PEDESTAL_HEIGHT: 6.0,
  SWING_DISTANCE: 7.5,
  BASE_SPEED: 6.8,
  SPEED_PER_LEVEL: 0.18,
  MAX_SPEED: 15.5,
  PERFECT_TOLERANCE: 0.28,
  COMBO_GROW_EVERY: 5,
  COMBO_GROW_AMOUNT: 0.45,
  MIN_SLAB_SIZE: 0.18,
  HUE_STEP: 11,
};

const COS30 = Math.cos(Math.PI / 6);
const SIN30 = Math.sin(Math.PI / 6);

// DOM elements
const canvas = document.getElementById("game-canvas");
const ctx = canvas.getContext("2d");

const hud = document.getElementById("hud");
const scoreDisplay = document.getElementById("score-display");
const comboBadge = document.getElementById("combo-badge");
const hudBest = document.getElementById("hud-best");
const muteBtn = document.getElementById("mute-btn");
const muteIcon = document.getElementById("mute-icon");

const startOverlay = document.getElementById("start-overlay");
const startBtn = document.getElementById("start-btn");
const startBest = document.getElementById("start-best");

const gameoverOverlay = document.getElementById("gameover-overlay");
const finalScoreEl = document.getElementById("final-score");
const newBestTag = document.getElementById("new-best-tag");
const overBest = document.getElementById("over-best");
const overCombo = document.getElementById("over-combo");
const overPerfects = document.getElementById("over-perfects");
const restartBtn = document.getElementById("restart-btn");

const pauseOverlay = document.getElementById("pause-overlay");
const resumeBtn = document.getElementById("resume-btn");

// Game state
let state = "menu"; // "menu" | "playing" | "paused" | "gameover"
let stack = [];
let activeBlock = null;
let debris = [];
let ripples = [];
let popups = [];
let stars = [];

let score = 0;
let bestScore = 0;
let combo = 0;
let maxCombo = 0;
let totalPerfects = 0;
let baseHue = Math.floor(Math.random() * 360);

// Camera state
let camY = 0;
let targetCamY = 0;
let camZoom = 1;
let targetCamZoom = 1;
let shakeTime = 0;
let shakeStrength = 0;

let width = window.innerWidth;
let height = window.innerHeight;
let dpr = Math.min(window.devicePixelRatio || 1, 2);
let lastTime = performance.now();
let firstFrameSignaled = false;
let sdkPaused = false; // true between ytgame onPause and onResume: ALL execution stops
let rafId = 0;
let gameOverCooldown = 0;

function initStars() {
  stars = [];
  for (let i = 0; i < 65; i++) {
    stars.push({
      x: Math.random(),
      y: Math.random() * 0.72,
      r: 0.7 + Math.random() * 1.6,
      phase: Math.random() * Math.PI * 2,
      speed: 1.2 + Math.random() * 2.2,
    });
  }
}

function resize() {
  width = window.innerWidth;
  height = window.innerHeight;
  dpr = Math.min(window.devicePixelRatio || 1, 2);
  canvas.width = Math.floor(width * dpr);
  canvas.height = Math.floor(height * dpr);
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
}

function getScale() {
  const minDim = Math.min(width, height);
  return Math.max(20, Math.min(44, minDim / 15.5)) * camZoom;
}

function project(px, py, pz) {
  const scale = getScale();
  const isoX = (px - pz) * COS30;
  const isoY = (px + pz) * SIN30 - (py - camY) * 1.15;
  return {
    x: width * 0.5 + isoX * scale,
    y: height * 0.62 + isoY * scale,
  };
}

function hsl(h, s, l, a = 1) {
  const hue = ((h % 360) + 360) % 360;
  return `hsla(${hue}, ${s}%, ${l}%, ${a})`;
}

function lerp(a, b, t) {
  return a + (b - a) * t;
}

function lerpRGB(c1, c2, t) {
  return [
    Math.round(lerp(c1[0], c2[0], t)),
    Math.round(lerp(c1[1], c2[1], t)),
    Math.round(lerp(c1[2], c2[2], t)),
  ];
}

function drawBackground(timeSec) {
  // Smooth altitude progression: Day -> Sunset -> Twilight -> Space
  const alt = Math.min(1, score / 45);
  const stops = [
    { top: [30, 64, 175], bot: [125, 211, 252] },   // Day sky
    { top: [88, 28, 135], bot: [251, 146, 60] },    // Golden sunset
    { top: [15, 23, 42], bot: [76, 29, 149] },      // Twilight
    { top: [3, 7, 18], bot: [15, 23, 42] },         // Deep space
  ];

  const seg = alt * (stops.length - 1);
  const i = Math.min(stops.length - 2, Math.floor(seg));
  const f = seg - i;

  const topCol = lerpRGB(stops[i].top, stops[i + 1].top, f);
  const botCol = lerpRGB(stops[i].bot, stops[i + 1].bot, f);

  const grad = ctx.createLinearGradient(0, 0, 0, height);
  grad.addColorStop(0, `rgb(${topCol[0]}, ${topCol[1]}, ${topCol[2]})`);
  grad.addColorStop(1, `rgb(${botCol[0]}, ${botCol[1]}, ${botCol[2]})`);
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, width, height);

  // Subtle stars fade in above floor 12
  const starAlpha = Math.max(0, Math.min(1, (score - 10) / 22));
  if (starAlpha > 0.01) {
    for (const s of stars) {
      const twinkle = 0.45 + 0.55 * Math.sin(timeSec * s.speed + s.phase);
      ctx.fillStyle = `rgba(255, 255, 255, ${starAlpha * twinkle * 0.85})`;
      ctx.beginPath();
      ctx.arc(s.x * width, s.y * height, s.r, 0, Math.PI * 2);
      ctx.fill();
    }
  }
}

function drawIsoBox(box, alpha = 1) {
  const x0 = box.x - box.w * 0.5;
  const x1 = box.x + box.w * 0.5;
  const z0 = box.z - box.d * 0.5;
  const z1 = box.z + box.d * 0.5;
  const y0 = box.y;
  const y1 = box.y + box.h;

  // 7 visible corners of an isometric box
  const tBack = project(x0, y1, z0);
  const tRight = project(x1, y1, z0);
  const tFront = project(x1, y1, z1);
  const tLeft = project(x0, y1, z1);

  const bRight = project(x1, y0, z0);
  const bFront = project(x1, y0, z1);
  const bLeft = project(x0, y0, z1);

  const sat = box.isPedestal ? 22 : 76;
  const topL = box.isPedestal ? 30 : 64;
  const leftL = box.isPedestal ? 22 : 52;
  const rightL = box.isPedestal ? 16 : 41;

  // Left-front face (z = z1)
  ctx.beginPath();
  ctx.moveTo(tLeft.x, tLeft.y);
  ctx.lineTo(tFront.x, tFront.y);
  ctx.lineTo(bFront.x, bFront.y);
  ctx.lineTo(bLeft.x, bLeft.y);
  ctx.closePath();
  ctx.fillStyle = hsl(box.hue, sat, leftL, alpha);
  ctx.fill();

  // Right-front face (x = x1)
  ctx.beginPath();
  ctx.moveTo(tFront.x, tFront.y);
  ctx.lineTo(tRight.x, tRight.y);
  ctx.lineTo(bRight.x, bRight.y);
  ctx.lineTo(bFront.x, bFront.y);
  ctx.closePath();
  ctx.fillStyle = hsl(box.hue, sat, rightL, alpha);
  ctx.fill();

  // Top face (y = y1)
  ctx.beginPath();
  ctx.moveTo(tBack.x, tBack.y);
  ctx.lineTo(tRight.x, tRight.y);
  ctx.lineTo(tFront.x, tFront.y);
  ctx.lineTo(tLeft.x, tLeft.y);
  ctx.closePath();
  ctx.fillStyle = hsl(box.hue, sat, topL, alpha);
  ctx.fill();

  // Crisp top highlight stroke
  ctx.strokeStyle = `rgba(255, 255, 255, ${0.22 * alpha})`;
  ctx.lineWidth = 1;
  ctx.stroke();
}

function drawRipples() {
  for (const r of ripples) {
    const pad = r.progress * 1.9;
    const x0 = r.x - r.w * 0.5 - pad;
    const x1 = r.x + r.w * 0.5 + pad;
    const z0 = r.z - r.d * 0.5 - pad;
    const z1 = r.z + r.d * 0.5 + pad;

    const p0 = project(x0, r.y, z0);
    const p1 = project(x1, r.y, z0);
    const p2 = project(x1, r.y, z1);
    const p3 = project(x0, r.y, z1);

    ctx.beginPath();
    ctx.moveTo(p0.x, p0.y);
    ctx.lineTo(p1.x, p1.y);
    ctx.lineTo(p2.x, p2.y);
    ctx.lineTo(p3.x, p3.y);
    ctx.closePath();

    const alpha = Math.max(0, 1 - r.progress);
    ctx.strokeStyle = r.gold
      ? `rgba(253, 224, 71, ${alpha * 0.95})`
      : `rgba(255, 255, 255, ${alpha * 0.85})`;
    ctx.lineWidth = (1 - r.progress * 0.5) * (r.gold ? 4 : 2.5);
    ctx.stroke();
  }
}

function drawPopups() {
  for (const p of popups) {
    const pos = project(p.x, p.y + p.age * 2.2, p.z);
    const alpha = Math.max(0, 1 - p.age / p.duration);
    ctx.save();
    ctx.font = `900 ${p.size}px -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`;
    ctx.textAlign = "center";
    ctx.fillStyle = p.color.replace("ALPHA", alpha.toFixed(3));
    ctx.shadowColor = "rgba(0,0,0,0.35)";
    ctx.shadowBlur = 8;
    ctx.fillText(p.text, pos.x, pos.y);
    ctx.restore();
  }
}

function resetTower() {
  baseHue = Math.floor(Math.random() * 360);
  stack = [
    {
      x: 0,
      z: 0,
      w: CONFIG.BASE_SIZE,
      d: CONFIG.BASE_SIZE,
      y: -CONFIG.PEDESTAL_HEIGHT,
      h: CONFIG.PEDESTAL_HEIGHT,
      hue: baseHue,
      isPedestal: true,
    },
    {
      x: 0,
      z: 0,
      w: CONFIG.BASE_SIZE,
      d: CONFIG.BASE_SIZE,
      y: 0,
      h: CONFIG.BLOCK_HEIGHT,
      hue: baseHue,
    },
  ];
  debris = [];
  ripples = [];
  popups = [];
  score = 0;
  combo = 0;
  maxCombo = 0;
  totalPerfects = 0;
  camY = 0;
  targetCamY = 0;
  camZoom = 1;
  targetCamZoom = 1;
  updateHud();
}

function spawnNextBlock() {
  const prev = stack[stack.length - 1];
  const level = stack.length - 1; // 1 for first moving slab
  const axis = level % 2 === 1 ? "x" : "z";
  const dir = Math.random() < 0.5 ? 1 : -1;
  const speed = Math.min(
    CONFIG.MAX_SPEED,
    CONFIG.BASE_SPEED + level * CONFIG.SPEED_PER_LEVEL
  );

  activeBlock = {
    x: axis === "x" ? prev.x - dir * CONFIG.SWING_DISTANCE : prev.x,
    z: axis === "z" ? prev.z - dir * CONFIG.SWING_DISTANCE : prev.z,
    w: prev.w,
    d: prev.d,
    y: prev.y + prev.h,
    h: CONFIG.BLOCK_HEIGHT,
    hue: baseHue + level * CONFIG.HUE_STEP,
    axis,
    dir,
    speed,
    origin: axis === "x" ? prev.x : prev.z,
  };

  targetCamY = Math.max(0, activeBlock.y - 2.5);
}

function updateHud() {
  scoreDisplay.textContent = String(score);
  hudBest.textContent = String(bestScore);
  startBest.textContent = String(bestScore);

  if (combo >= 2) {
    comboBadge.textContent = `PERFECT x${combo}`;
    comboBadge.classList.remove("hidden");
  } else {
    comboBadge.classList.add("hidden");
  }
}

function popScore() {
  scoreDisplay.classList.remove("pop");
  void scoreDisplay.offsetWidth;
  scoreDisplay.classList.add("pop");
  setTimeout(() => scoreDisplay.classList.remove("pop"), 120);
}

function addPopup(text, x, y, z, color = "rgba(255,255,255,ALPHA)", size = 18) {
  popups.push({ text, x, y, z, color, size, age: 0, duration: 0.9 });
}

function startGame() {
  sfx.unlock();
  resetTower();
  spawnNextBlock();
  state = "playing";
  startOverlay.classList.add("hidden");
  gameoverOverlay.classList.add("hidden");
  pauseOverlay.classList.add("hidden");
  hud.classList.remove("hidden");
}

function triggerGameOver() {
  state = "gameover";
  gameOverCooldown = 0.35;
  activeBlock = null;
  sfx.playGameOver();

  shakeTime = 0.28;
  shakeStrength = 8;

  // Zoom out smoothly to show the full tower
  const towerHeight = Math.max(1, stack.length - 1);
  targetCamY = towerHeight * 0.45;
  targetCamZoom = Math.max(0.42, Math.min(0.95, 11 / (towerHeight + 10)));

  const isNewBest = score > bestScore;
  if (isNewBest) {
    bestScore = score;
    ytBridge.saveBestScore(bestScore);
  }
  ytBridge.sendScore(bestScore);

  finalScoreEl.textContent = String(score);
  overBest.textContent = String(bestScore);
  overCombo.textContent = String(maxCombo);
  overPerfects.textContent = String(totalPerfects);
  newBestTag.classList.toggle("hidden", !isNewBest);

  hud.classList.add("hidden");
  gameoverOverlay.classList.remove("hidden");
  updateHud();
}

function dropActiveBlock() {
  if (state !== "playing" || !activeBlock) return;

  const prev = stack[stack.length - 1];
  const curr = activeBlock;
  const axis = curr.axis;
  const sizeKey = axis === "x" ? "w" : "d";

  const delta = curr[axis] - prev[axis];
  const absDelta = Math.abs(delta);

  // Perfect drop!
  if (absDelta <= CONFIG.PERFECT_TOLERANCE) {
    curr[axis] = prev[axis];
    combo += 1;
    totalPerfects += 1;
    if (combo > maxCombo) maxCombo = combo;

    let expanded = false;
    if (combo > 0 && combo % CONFIG.COMBO_GROW_EVERY === 0) {
      const nextW = Math.min(CONFIG.BASE_SIZE, curr.w + CONFIG.COMBO_GROW_AMOUNT);
      const nextD = Math.min(CONFIG.BASE_SIZE, curr.d + CONFIG.COMBO_GROW_AMOUNT);
      if (nextW > curr.w + 0.01 || nextD > curr.d + 0.01) {
        curr.w = nextW;
        curr.d = nextD;
        expanded = true;
      }
    }

    stack.push({
      x: curr.x,
      z: curr.z,
      w: curr.w,
      d: curr.d,
      y: curr.y,
      h: curr.h,
      hue: curr.hue,
    });

    ripples.push({
      x: curr.x,
      z: curr.z,
      w: curr.w,
      d: curr.d,
      y: curr.y + curr.h,
      progress: 0,
      gold: expanded || combo >= 3,
    });

    if (expanded) {
      sfx.playExpand();
      addPopup("EXPANDED!", curr.x, curr.y + 1.5, curr.z, "rgba(253,224,71,ALPHA)", 22);
    } else {
      sfx.playPerfect(combo);
      addPopup(
        combo >= 2 ? `PERFECT x${combo}` : "PERFECT!",
        curr.x,
        curr.y + 1.4,
        curr.z,
        "rgba(255,255,255,ALPHA)",
        18
      );
    }

    score += 1;
    popScore();
    updateHud();
    spawnNextBlock();
    return;
  }

  // Overlap calculation
  const overlap = prev[sizeKey] - absDelta;
  if (overlap <= CONFIG.MIN_SLAB_SIZE) {
    // Complete miss -> entire slab tumbles off
    debris.push({
      x: curr.x,
      z: curr.z,
      w: curr.w,
      d: curr.d,
      y: curr.y,
      h: curr.h,
      hue: curr.hue,
      vx: axis === "x" ? Math.sign(delta || curr.dir) * 2.2 : 0,
      vz: axis === "z" ? Math.sign(delta || curr.dir) * 2.2 : 0,
      vy: 0.5,
      alpha: 1,
    });
    triggerGameOver();
    return;
  }

  // Partial overlap -> keep overlapping slab, slice overhang as falling debris
  const keepCenter = prev[axis] + delta * 0.5;
  const placed = {
    x: curr.x,
    z: curr.z,
    w: curr.w,
    d: curr.d,
    y: curr.y,
    h: curr.h,
    hue: curr.hue,
  };
  placed[axis] = keepCenter;
  placed[sizeKey] = overlap;
  stack.push(placed);

  const cutSize = absDelta;
  const cutCenter = keepCenter + Math.sign(delta) * (overlap * 0.5 + cutSize * 0.5);
  const cutPiece = {
    x: curr.x,
    z: curr.z,
    w: curr.w,
    d: curr.d,
    y: curr.y,
    h: curr.h,
    hue: curr.hue,
    vx: axis === "x" ? Math.sign(delta) * 2.4 : 0,
    vz: axis === "z" ? Math.sign(delta) * 2.4 : 0,
    vy: 0.2,
    alpha: 1,
  };
  cutPiece[axis] = cutCenter;
  cutPiece[sizeKey] = cutSize;
  debris.push(cutPiece);

  combo = 0;
  sfx.playPlace();
  score += 1;
  popScore();
  updateHud();
  spawnNextBlock();
}

function update(dt) {
  if (gameOverCooldown > 0) {
    gameOverCooldown = Math.max(0, gameOverCooldown - dt);
  }

  if (shakeTime > 0) {
    shakeTime = Math.max(0, shakeTime - dt);
  }

  // Smooth camera glide
  const camLerp = 1 - Math.exp(-7 * dt);
  camY = lerp(camY, targetCamY, camLerp);
  camZoom = lerp(camZoom, targetCamZoom, 1 - Math.exp(-5 * dt));

  if (state === "playing" && activeBlock) {
    const axis = activeBlock.axis;
    activeBlock[axis] += activeBlock.dir * activeBlock.speed * dt;
    const offset = activeBlock[axis] - activeBlock.origin;
    if (offset > CONFIG.SWING_DISTANCE) {
      activeBlock[axis] = activeBlock.origin + CONFIG.SWING_DISTANCE;
      activeBlock.dir = -1;
    } else if (offset < -CONFIG.SWING_DISTANCE) {
      activeBlock[axis] = activeBlock.origin - CONFIG.SWING_DISTANCE;
      activeBlock.dir = 1;
    }
  }

  // Falling debris physics
  for (let i = debris.length - 1; i >= 0; i--) {
    const d = debris[i];
    d.vy -= 26 * dt;
    d.x += d.vx * dt;
    d.z += d.vz * dt;
    d.y += d.vy * dt;
    d.alpha -= dt * 0.95;
    if (d.alpha <= 0 || d.y < camY - 25) {
      debris.splice(i, 1);
    }
  }

  // Perfect ripples
  for (let i = ripples.length - 1; i >= 0; i--) {
    ripples[i].progress += dt * 2.4;
    if (ripples[i].progress >= 1) {
      ripples.splice(i, 1);
    }
  }

  // Floating popups
  for (let i = popups.length - 1; i >= 0; i--) {
    popups[i].age += dt;
    if (popups[i].age >= popups[i].duration) {
      popups.splice(i, 1);
    }
  }
}

function render(nowMs) {
  const timeSec = nowMs * 0.001;
  drawBackground(timeSec);

  ctx.save();
  if (shakeTime > 0) {
    const mag = shakeStrength * (shakeTime / 0.28);
    ctx.translate((Math.random() - 0.5) * mag, (Math.random() - 0.5) * mag);
  }

  // Collect renderables sorted cleanly back-to-front
  const topY = stack.length > 0 ? stack[stack.length - 1].y : 0;
  const backDebris = [];
  const frontDebris = [];
  for (const d of debris) {
    const topBlock = stack[stack.length - 1];
    if (topBlock && d.x + d.z < topBlock.x + topBlock.z) {
      backDebris.push(d);
    } else {
      frontDebris.push(d);
    }
  }

  for (const d of backDebris) {
    drawIsoBox(d, Math.max(0, d.alpha));
  }

  // Only draw visible tower slice (pedestal + recent ~45 floors, or all on gameover)
  const startIdx = state === "gameover" ? 0 : Math.max(0, stack.length - 48);
  for (let i = startIdx; i < stack.length; i++) {
    drawIsoBox(stack[i], 1);
  }

  drawRipples();

  if (activeBlock && activeBlock.y >= topY) {
    drawIsoBox(activeBlock, 1);
  }

  for (const d of frontDebris) {
    drawIsoBox(d, Math.max(0, d.alpha));
  }

  drawPopups();
  ctx.restore();
}

function loop(now) {
  const dt = Math.min(0.05, Math.max(0, (now - lastTime) / 1000));
  lastTime = now;

  if (state !== "paused") {
    update(dt);
  }
  render(now);

  if (!firstFrameSignaled) {
    firstFrameSignaled = true;
    // Menu is now on screen and interactive.
    ytBridge.gameReady();
  }

  if (!sdkPaused) {
    rafId = requestAnimationFrame(loop);
  }
}

// Input handlers
function handleAction(e) {
  if (sdkPaused) return;
  if (e && e.target && e.target.closest && e.target.closest("#mute-btn")) {
    return;
  }
  if (state === "playing") {
    dropActiveBlock();
  } else if (state === "menu") {
    startGame();
  } else if (state === "gameover" && gameOverCooldown <= 0) {
    startGame();
  }
}

canvas.addEventListener("pointerdown", (e) => {
  e.preventDefault();
  handleAction(e);
});

startBtn.addEventListener("click", (e) => {
  e.stopPropagation();
  startGame();
});

restartBtn.addEventListener("click", (e) => {
  e.stopPropagation();
  startGame();
});

gameoverOverlay.addEventListener("pointerdown", (e) => {
  if (e.target === gameoverOverlay && gameOverCooldown <= 0) {
    startGame();
  }
});

resumeBtn.addEventListener("click", () => {
  if (state === "paused" && !sdkPaused) {
    state = "playing";
    pauseOverlay.classList.add("hidden");
    lastTime = performance.now();
  }
});

muteBtn.addEventListener("click", (e) => {
  e.stopPropagation();
  const next = !sfx.enabled;
  sfx.setEnabled(next);
  muteIcon.textContent = next ? "🔊" : "🔇";
});

window.addEventListener("keydown", (e) => {
  if (e.code === "Space" || e.code === "Enter") {
    e.preventDefault();
    if (sdkPaused) return;
    if (state === "paused") {
      state = "playing";
      pauseOverlay.classList.add("hidden");
      lastTime = performance.now();
    } else {
      handleAction();
    }
  }
});

window.addEventListener("resize", resize);

// YouTube Playables lifecycle hooks
ytBridge.onAudioEnabledChange((enabled) => {
  // YouTube mute always wins over any in-game control.
  sfx.setPlatformAudio(enabled);
  muteIcon.textContent = sfx.enabled ? "🔊" : "🔇";
});

ytBridge.onPause(() => {
  // Playables rule: stop game loop, rendering, audio and input until onResume.
  sdkPaused = true;
  if (rafId) cancelAnimationFrame(rafId);
  rafId = 0;
  sfx.pause();
  if (state === "playing") {
    // Keep the player's run safe; they tap RESUME when they come back.
    state = "paused";
    pauseOverlay.classList.remove("hidden");
  }
});

ytBridge.onResume(() => {
  if (!sdkPaused) return;
  sdkPaused = false;
  sfx.resume();
  lastTime = performance.now();
  if (!rafId) rafId = requestAnimationFrame(loop);
});

// Boot
async function init() {
  initStars();
  resize();
  // Loading has started and the canvas background is visible.
  ytBridge.firstFrameReady();

  if (ytBridge.isYouTube()) {
    // YouTube provides its own mute button; don't show a look-alike next to it.
    muteBtn.classList.add("hidden");
  }
  sfx.setPlatformAudio(ytBridge.isAudioEnabled());
  muteIcon.textContent = sfx.enabled ? "🔊" : "🔇";

  bestScore = await ytBridge.loadBestScore();
  resetTower();
  updateHud();
  rafId = requestAnimationFrame(loop);
}

init();
