use tauri::{AppHandle, Manager};
use tauri_plugin_notification::NotificationExt;

#[tauri::command]
pub fn send_notification(app: AppHandle, title: String, body: String) -> Result<(), String> {
    log::debug!("Sending notification: {}", title);
    app.notification()
        .builder()
        .title(&title)
        .body(&body)
        .show()
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn update_tray_tooltip(app: AppHandle, tooltip: String) -> Result<(), String> {
    if let Some(tray) = app.tray_by_id("main") {
        tray.set_tooltip(Some(&tooltip))
            .map_err(|e| e.to_string())
    } else {
        Err("tray not found".to_string())
    }
}

/// Sets the dock/taskbar badge count.
///
/// On macOS this sets the dock badge label. On other platforms this uses
/// `set_badge_count` on the main window, which is supported on Linux (via
/// libunity) but is a no-op on Windows.
#[tauri::command]
pub fn set_badge_count(app: AppHandle, count: u32) -> Result<(), String> {
    log::debug!("Badge count: {}", count);
    if let Some(window) = app.get_webview_window("main") {
        let value = if count > 0 { Some(count as i64) } else { None };
        window
            .set_badge_count(value)
            .map_err(|e| e.to_string())
    } else {
        Err("main window not found".to_string())
    }
}
