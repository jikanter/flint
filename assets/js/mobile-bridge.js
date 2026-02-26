// Mobile bridge — detects Tauri mobile context and wires native integrations.
// Only activates when running inside the Flint mobile Tauri shell.
// Mirrors the architecture of desktop-bridge.js.

const isTauri = !!window.__TAURI__;
const isMobile =
  isTauri && /iPhone|iPad|iPod|Android/i.test(navigator.userAgent);
const isIOS = isTauri && /iPhone|iPad|iPod/i.test(navigator.userAgent);
const isAndroid = isTauri && /Android/i.test(navigator.userAgent);

if (isMobile) {
  initMobileBridge();
}

async function initMobileBridge() {
  const { invoke } = window.__TAURI__.core;
  const { listen } = window.__TAURI__.event;

  console.log("[Flint Mobile] Bridge active on", isIOS ? "iOS" : "Android");

  // Tag the document for platform-specific CSS
  document.documentElement.dataset.platform = isIOS ? "ios" : "android";
  document.documentElement.classList.add("flint-mobile");

  // ── 1. Native notifications ──
  // Monkey-patch Notification so BrowserNotify hook routes to native.
  window.Notification = class FlintMobileNotification {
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
      }).catch((err) =>
        console.warn("[Flint Mobile] notification error:", err)
      );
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

  // ── 2. Haptic feedback ──
  function haptic(type) {
    invoke("haptic_feedback", { feedbackType: type }).catch(() => {});
  }

  // Hook into LiveView phx: events for haptics
  window.addEventListener("phx:message-sent", () => haptic("light"));
  window.addEventListener("phx:mention-received", () => haptic("medium"));
  window.addEventListener("phx:voice-joined", () => haptic("success"));

  // General-purpose haptic event for LiveView hooks
  window.addEventListener("flint:haptic", (e) => {
    haptic(e.detail?.style ?? "medium");
  });

  // ── 3. Voice channel lifecycle → background audio ──
  window.addEventListener("flint:voice-joined", () => {
    // On mobile, these invoke native audio session management.
    // iOS: AVAudioSession.setCategory(.playAndRecord, mode: .voiceChat)
    // Android: Start foreground service for background audio
    invoke("activate_audio_session").catch((err) => {
      console.warn("[Flint Mobile] audio session activation skipped:", err);
    });
  });

  window.addEventListener("flint:voice-left", () => {
    invoke("deactivate_audio_session").catch(() => {});
  });

  // ── 4. Push notification token registration ──
  async function registerPushToken() {
    try {
      const token = await invoke("get_push_token");
      if (token) {
        // POST device token to Phoenix server
        const csrfMeta = document.querySelector("meta[name='csrf-token']");
        const csrfToken = csrfMeta ? csrfMeta.getAttribute("content") : "";

        await fetch("/api/mobile/device_tokens", {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "x-csrf-token": csrfToken,
          },
          body: JSON.stringify({
            token: token,
            platform: isIOS ? "apns" : "fcm",
          }),
        });
        console.log("[Flint Mobile] Push token registered");
      }
    } catch (e) {
      // Push token registration is best-effort; don't block app start
      console.warn("[Flint Mobile] Push token registration skipped:", e);
    }
  }
  registerPushToken();

  // ── 5. Deep link from notification tap ──
  await listen("deep-link-navigate", (event) => {
    const path = event.payload;
    if (path && typeof path === "string") {
      window.location.href = path;
    }
  });

  // ── 6. Safe area inset reporting ──
  // Set CSS custom properties for native safe area insets.
  // The env() CSS function handles this for most cases, but explicit
  // properties allow finer control in JS-driven layouts.
  function updateSafeAreaVars() {
    const root = document.documentElement;
    // These are set from env() values computed by the browser engine
    const style = getComputedStyle(root);
    root.style.setProperty(
      "--flint-safe-top",
      style.getPropertyValue("env(safe-area-inset-top)") || "0px"
    );
    root.style.setProperty(
      "--flint-safe-bottom",
      style.getPropertyValue("env(safe-area-inset-bottom)") || "0px"
    );
  }
  updateSafeAreaVars();
  window.addEventListener("orientationchange", () => {
    setTimeout(updateSafeAreaVars, 100);
  });

  // ── 7. Keyboard height tracking ──
  if (window.visualViewport) {
    const fullHeight = window.visualViewport.height;
    window.visualViewport.addEventListener("resize", () => {
      const keyboardHeight = Math.max(
        0,
        fullHeight - window.visualViewport.height
      );
      document.documentElement.style.setProperty(
        "--keyboard-height",
        `${keyboardHeight}px`
      );
      window.dispatchEvent(
        new CustomEvent("flint:keyboard-height", {
          detail: { keyboardHeight },
        })
      );
    });
  }

  // ── 8. Share sheet ──
  window.addEventListener("flint:share", async (e) => {
    const { title, text, url } = e.detail || {};
    // Use Web Share API which is available in mobile WebViews
    if (navigator.share) {
      try {
        await navigator.share({ title, text, url });
      } catch (err) {
        if (err.name !== "AbortError") {
          console.warn("[Flint Mobile] share error:", err);
        }
      }
    } else if (navigator.clipboard) {
      await navigator.clipboard.writeText(url || text || "");
    }
  });

  // ── 9. Badge count sync ──
  // Same pattern as desktop-bridge: observe DOM for mention badges
  const badgeObserver = new MutationObserver(() => {
    const badges = document.querySelectorAll('[data-badge-type="mention"]');
    let totalMentions = 0;
    badges.forEach((el) => {
      const num = parseInt(el.textContent, 10);
      if (!isNaN(num)) totalMentions += num;
    });
    // Set app icon badge (iOS only; Android handled by notification count)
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

  if (!startObserving()) {
    const bodyObserver = new MutationObserver(() => {
      if (startObserving()) {
        bodyObserver.disconnect();
      }
    });
    bodyObserver.observe(document.body, { childList: true, subtree: true });
    setTimeout(() => bodyObserver.disconnect(), 60000);
  }

  // ── 10. Offline error boundary ──
  // Reuse same pattern as desktop bridge for connectivity overlay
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
        padding: env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left);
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
        <p style="font-size: 14px; color: #8A7E76; margin: 0 0 24px;">Check your network connection</p>
        <button onclick="window.location.reload()" style="
          background: #E8613C; color: white; border: none; padding: 12px 32px;
          border-radius: 12px; font-size: 16px; cursor: pointer; font-family: inherit;
          min-height: 44px;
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

  let disconnectTimeout = null;
  window.addEventListener("phx:disconnect", () => {
    console.log("[Flint Mobile] LiveView disconnected");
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

  // Also listen for browser online/offline events
  window.addEventListener("offline", () => {
    disconnectTimeout = setTimeout(createOfflineOverlay, 2000);
  });

  window.addEventListener("online", () => {
    clearTimeout(disconnectTimeout);
    removeOfflineOverlay();
  });
}

export { isMobile, isIOS, isAndroid };
