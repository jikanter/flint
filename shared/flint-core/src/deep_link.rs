use tauri::Manager;

/// Handles a `flint://` deep link by validating the path and navigating
/// the WebView. Shared between desktop and mobile Tauri apps.
pub fn handle_deep_link(app: &tauri::AppHandle, url: &str) {
    log::info!("Deep link received: {}", url);

    if let Some(path) = url.strip_prefix("flint://") {
        let allowed_prefixes = [
            "invite/",
            "chat/",
            "dm/",
            "users/",
            "magic-link/",
        ];
        let is_allowed = allowed_prefixes.iter().any(|prefix| path.starts_with(prefix));

        if !is_allowed {
            log::warn!("Rejected deep link with unknown path: {}", path);
            return;
        }

        // Reject path traversal attempts
        if path.contains("..") {
            log::warn!("Rejected deep link with path traversal: {}", path);
            return;
        }

        // magic-link/TOKEN → /users/log-in/TOKEN
        let nav_path = if let Some(token) = path.strip_prefix("magic-link/") {
            format!("/users/log-in/{}", token)
        } else {
            format!("/{}", path)
        };

        if let Some(window) = app.get_webview_window("main") {
            let _ = window.show();
            let _ = window.set_focus();
            let _ = window.eval(&format!(
                "window.location.href = '{}';",
                nav_path.replace('\'', "\\'")
            ));
        }
    }
}
