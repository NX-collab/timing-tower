/**
 * Thin wrapper around the YouTube Playables SDK (`window.ytgame`).
 * Safely falls back to browser localStorage when played outside YouTube.
 */

const STORAGE_KEY = "timing_tower_save_v1";

function getSDK() {
  return typeof window !== "undefined" && window.ytgame ? window.ytgame : null;
}

export const ytBridge = {
  isYouTube() {
    const sdk = getSDK();
    return Boolean(sdk && sdk.IN_PLAYABLES_ENV);
  },

  firstFrameReady() {
    const sdk = getSDK();
    try {
      sdk?.game?.firstFrameReady?.();
    } catch {
      // Ignore outside YouTube environment
    }
  },

  gameReady() {
    const sdk = getSDK();
    try {
      sdk?.game?.gameReady?.();
    } catch {
      // Ignore outside YouTube environment
    }
  },

  isAudioEnabled() {
    const sdk = getSDK();
    try {
      if (sdk?.system?.isAudioEnabled) {
        return Boolean(sdk.system.isAudioEnabled());
      }
    } catch {
      // Fallback
    }
    return true;
  },

  onAudioEnabledChange(callback) {
    const sdk = getSDK();
    try {
      sdk?.system?.onAudioEnabledChange?.(callback);
    } catch {
      // Ignore
    }
  },

  onPause(callback) {
    const sdk = getSDK();
    try {
      sdk?.system?.onPause?.(callback);
    } catch {
      // Ignore
    }
  },

  onResume(callback) {
    const sdk = getSDK();
    try {
      sdk?.system?.onResume?.(callback);
    } catch {
      // Ignore
    }
  },

  sendScore(score) {
    const sdk = getSDK();
    try {
      sdk?.engagement?.sendScore?.({ value: Math.max(0, Math.floor(score)) });
    } catch {
      // Ignore
    }
  },

  async loadBestScore() {
    const sdk = getSDK();
    if (sdk?.game?.loadData) {
      try {
        const raw = await sdk.game.loadData();
        if (raw) {
          const parsed = JSON.parse(raw);
          if (typeof parsed.best === "number") return parsed.best;
        }
      } catch {
        // Fall through to localStorage
      }
    }
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (typeof parsed.best === "number") return parsed.best;
      }
    } catch {
      // Ignore storage errors
    }
    return 0;
  },

  async saveBestScore(best) {
    const payload = JSON.stringify({ best: Math.max(0, Math.floor(best)) });
    try {
      localStorage.setItem(STORAGE_KEY, payload);
    } catch {
      // Ignore storage errors
    }
    const sdk = getSDK();
    if (sdk?.game?.saveData) {
      try {
        await sdk.game.saveData(payload);
      } catch {
        // Ignore SDK errors outside YouTube
      }
    }
  },
};
