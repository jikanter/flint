// Desktop bridge — detects Tauri context and wires native integrations.
// Only activates when running inside the Tauri desktop shell.
// Uses window.__TAURI__ globals (withGlobalTauri: true in tauri.conf.json)
// instead of npm imports, since this JS is bundled by Phoenix's esbuild.

const isDesktop = !!window.__TAURI__;

if (isDesktop) {
  initDesktopBridge();
}

async function initDesktopBridge() {
  const { listen } = window.__TAURI__.event;
  const { invoke } = window.__TAURI__.core;

  console.log("[Flint Desktop] Bridge active");

  // ── 1. Native notifications ──
  // Monkey-patch the Notification constructor so the existing BrowserNotify
  // hook transparently routes to native OS notifications.
  window.Notification = class FlintNotification {
    static get permission() {
      return "granted";
    }
    static requestPermission() {
      return Promise.resolve("granted");
    }
    constructor(title, options = {}) {
      invoke("send_notification", {
        title: title,
        body: options.body || "",
      }).catch((err) => console.warn("[Flint Desktop] notification error:", err));

      this._handlers = {};
      this._onclick = null;
      this._onclose = null;
      this._onerror = null;
      this._onshow = null;
    }
    set onclick(fn) {
      this._onclick = fn;
    }
    get onclick() {
      return this._onclick;
    }
    set onclose(fn) {
      this._onclose = fn;
    }
    get onclose() {
      return this._onclose;
    }
    set onerror(fn) {
      this._onerror = fn;
    }
    get onerror() {
      return this._onerror;
    }
    set onshow(fn) {
      this._onshow = fn;
    }
    get onshow() {
      return this._onshow;
    }
    addEventListener(type, handler) {
      if (!this._handlers[type]) this._handlers[type] = [];
      this._handlers[type].push(handler);
    }
    removeEventListener(type, handler) {
      if (!this._handlers[type]) return;
      this._handlers[type] = this._handlers[type].filter((h) => h !== handler);
    }
    close() {}
  };

  // ── 2. Push-to-talk relay ──
  // Listen for PTT events from Tauri global shortcut and relay to VoiceChat hook.
  let pttActive = false;
  let wasMutedBeforePTT = true;

  await listen("ptt-press", () => {
    if (window.__flintVoice && !pttActive) {
      wasMutedBeforePTT = window.__flintVoice.isMuted();
      if (wasMutedBeforePTT) {
        window.__flintVoice.setMuted(false);
      }
      pttActive = true;
    }
  });

  await listen("ptt-release", () => {
    if (window.__flintVoice && pttActive) {
      if (wasMutedBeforePTT) {
        window.__flintVoice.setMuted(true);
      }
      pttActive = false;
    }
  });

  // ── 3. Tray status sync ──
  // Relay tray status changes to the LiveView via a custom DOM event
  // that the idle-detect hook or a direct push can pick up.
  await listen("tray-status-changed", (event) => {
    const status = event.payload;
    console.log("[Flint Desktop] Tray status changed:", status);
    // Dispatch a custom event that the LiveView hook can listen for
    const liveSocket = document.querySelector("[data-phx-main]");
    if (liveSocket) {
      liveSocket.dispatchEvent(
        new CustomEvent("phx:tray-status", { detail: { status }, bubbles: true })
      );
    }
  });

  // ── 4. Deep link navigation ──
  await listen("deep-link-navigate", (event) => {
    const path = event.payload;
    if (path && typeof path === "string") {
      window.location.href = path;
    }
  });

  // ── 5. Update check handler ──
  await listen("check-for-updates", async () => {
    try {
      // Updater and process plugins expose APIs on window.__TAURI__
      const updater = window.__TAURI__["updater"];
      const process = window.__TAURI__["process"];
      if (!updater || !process) {
        console.warn("[Flint Desktop] Updater plugins not available");
        return;
      }
      const update = await updater.check();
      if (update) {
        const confirmed = confirm(
          `Flint ${update.version} is available. Restart to update?`
        );
        if (confirmed) {
          await update.downloadAndInstall();
          await process.relaunch();
        }
      } else {
        invoke("send_notification", {
          title: "Flint",
          body: "You're on the latest version.",
        });
      }
    } catch (err) {
      console.warn("[Flint Desktop] Update check failed:", err);
    }
  });

  // ── 6. Badge count sync ──
  // Observe unread count changes from the DOM and update dock badge.
  const badgeObserver = new MutationObserver(() => {
    const badges = document.querySelectorAll('[data-badge-type="mention"]');
    let totalMentions = 0;
    badges.forEach((el) => {
      const num = parseInt(el.textContent, 10);
      if (!isNaN(num)) totalMentions += num;
    });
    invoke("set_badge_count", { count: totalMentions }).catch(() => {});
  });

  const startObserving = () => {
    const sidebar = document.getElementById("sidebar-drawer");
    if (sidebar) {
      badgeObserver.observe(sidebar, {
        childList: true,
        subtree: true,
        characterData: true,
      });
      return true;
    }
    return false;
  };

  // Try immediately, then use MutationObserver on body as fallback
  if (!startObserving()) {
    const bodyObserver = new MutationObserver(() => {
      if (startObserving()) {
        bodyObserver.disconnect();
      }
    });
    bodyObserver.observe(document.body, { childList: true, subtree: true });
    // Safety timeout — stop watching after 60s
    setTimeout(() => bodyObserver.disconnect(), 60000);
  }

  // ── 7. Offline error boundary ──
  // Show a branded overlay when the Phoenix server is unreachable.
  let offlineOverlay = null;

  function createOfflineOverlay() {
    if (offlineOverlay) return;
    offlineOverlay = document.createElement("div");
    offlineOverlay.id = "flint-offline-overlay";
    offlineOverlay.innerHTML = `
      <div style="
        position: fixed; inset: 0; z-index: 99999;
        display: flex; flex-direction: column; align-items: center; justify-content: center;
        background: #1A1614; color: #F5EDE6; font-family: 'DM Sans', sans-serif;
      ">
        <div style="
          width: 48px; height: 48px; border-radius: 50%;
          background: rgba(232, 97, 60, 0.2);
          animation: flint-pulse 2s ease-in-out infinite;
          display: flex; align-items: center; justify-content: center;
          margin-bottom: 24px;
        ">
          <svg width="24" height="24" viewBox="0 0 24 24" fill="none">
            <path d="M12 2L14.5 9.5L22 12L14.5 14.5L12 22L9.5 14.5L2 12L9.5 9.5L12 2Z" fill="#E8613C"/>
          </svg>
        </div>
        <p style="font-size: 18px; font-weight: 500; margin: 0 0 8px;">Reconnecting to Flint...</p>
        <p style="font-size: 14px; color: #8A7E76; margin: 0 0 24px;">The server appears to be unavailable</p>
        <button onclick="window.location.reload()" style="
          background: #E8613C; color: white; border: none; padding: 10px 24px;
          border-radius: 6px; font-size: 14px; cursor: pointer; font-family: inherit;
        ">Retry</button>
      </div>
      <style>
        @keyframes flint-pulse {
          0%, 100% { box-shadow: 0 0 0 0 rgba(232, 97, 60, 0.4); }
          50% { box-shadow: 0 0 0 20px rgba(232, 97, 60, 0); }
        }
      </style>
    `;
    document.body.appendChild(offlineOverlay);
  }

  function removeOfflineOverlay() {
    if (offlineOverlay) {
      offlineOverlay.remove();
      offlineOverlay = null;
    }
  }

  // Monitor LiveView socket connectivity
  // LiveView dispatches phx:disconnect and phx:reconnect on the window
  let disconnectTimeout = null;
  window.addEventListener("phx:disconnect", () => {
    console.log("[Flint Desktop] LiveView disconnected");
    // Wait 3 seconds before showing overlay (brief disconnects are normal)
    disconnectTimeout = setTimeout(createOfflineOverlay, 3000);
  });

  window.addEventListener("phx:page-loading-start", () => {
    clearTimeout(disconnectTimeout);
    removeOfflineOverlay();
  });

  window.addEventListener("phx:page-loading-stop", () => {
    clearTimeout(disconnectTimeout);
    removeOfflineOverlay();
  });
}

export { isDesktop };
