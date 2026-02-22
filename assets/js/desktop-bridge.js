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

      this._onclick = null;
    }
    set onclick(fn) {
      this._onclick = fn;
    }
    get onclick() {
      return this._onclick;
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
        pttActive = true;
      }
    }
  });

  await listen("ptt-release", () => {
    if (window.__flintVoice && pttActive) {
      window.__flintVoice.setMuted(true);
      pttActive = false;
    }
  });

  // ── 3. Deep link navigation ──
  await listen("deep-link-navigate", (event) => {
    const path = event.payload;
    if (path && typeof path === "string") {
      window.location.href = path;
    }
  });

  // ── 4. Update check handler ──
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

  // ── 5. Badge count sync ──
  // Observe unread count changes from the DOM and update dock badge.
  const badgeObserver = new MutationObserver(() => {
    const badges = document.querySelectorAll(
      '[class*="bg-red-500"][class*="rounded-full"]'
    );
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
    }
  };

  // Retry until sidebar exists (LiveView mounts asynchronously)
  const waitForSidebar = setInterval(() => {
    if (document.getElementById("sidebar-drawer")) {
      startObserving();
      clearInterval(waitForSidebar);
    }
  }, 1000);

  setTimeout(() => clearInterval(waitForSidebar), 30000);
}

export { isDesktop };
