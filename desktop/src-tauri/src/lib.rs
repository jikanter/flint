mod commands;
mod hotkeys;
mod tray;

use tauri::Manager;

fn handle_deep_link(app: &tauri::AppHandle, url: &str) {
    log::info!("Deep link received: {}", url);

    // Parse flint://invite/CODE → /invite/CODE
    // Parse flint://chat/servers/1 → /chat/servers/1
    if let Some(path) = url.strip_prefix("flint://") {
        // Only allow known safe path prefixes
        let allowed_prefixes = ["invite/", "chat/", "dm/", "users/"];
        let is_allowed = allowed_prefixes.iter().any(|prefix| path.starts_with(prefix));

        if !is_allowed {
            log::warn!("Rejected deep link with unknown path: {}", path);
            return;
        }

        // Sanitize: reject path traversal attempts
        if path.contains("..") {
            log::warn!("Rejected deep link with path traversal: {}", path);
            return;
        }

        let nav_path = format!("/{}", path);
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

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_notification::init())
        .plugin(tauri_plugin_deep_link::init())
        .plugin(tauri_plugin_global_shortcut::Builder::new().build())
        .plugin(tauri_plugin_autostart::init(
            tauri_plugin_autostart::MacosLauncher::LaunchAgent,
            None,
        ))
        .plugin(tauri_plugin_updater::Builder::new().build())
        .invoke_handler(tauri::generate_handler![
            commands::send_notification,
            commands::update_tray_tooltip,
            commands::set_badge_count
        ])
        .setup(|app| {
            log::info!("Flint desktop starting");
            #[cfg(desktop)]
            tray::create_tray(app.handle())?;

            #[cfg(desktop)]
            hotkeys::register_shortcuts(app.handle())?;

            // Deep link handling
            #[cfg(desktop)]
            {
                use tauri_plugin_deep_link::DeepLinkExt;

                // Handle deep link if app was launched via one (Windows/Linux CLI args)
                if let Ok(Some(urls)) = app.deep_link().get_current() {
                    for url in urls {
                        handle_deep_link(app.handle(), &url.to_string());
                    }
                }

                // Handle deep links when app is already running (macOS URL events, etc.)
                let handle = app.handle().clone();
                app.deep_link().on_open_url(move |event| {
                    for url in event.urls() {
                        handle_deep_link(&handle, &url.to_string());
                    }
                });
            }

            // Close to tray: hide window instead of closing app
            let app_handle = app.handle().clone();
            let window = app.get_webview_window("main").unwrap();
            window.on_window_event(move |event| {
                if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                    api.prevent_close();
                    if let Some(w) = app_handle.get_webview_window("main") {
                        let _ = w.hide();
                    }
                }
            });

            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error while running Flint");
}
