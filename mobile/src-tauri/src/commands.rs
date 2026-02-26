use tauri::AppHandle;
use tauri_plugin_notification::NotificationExt;

/// Returns the current platform: "ios", "android", or "desktop".
#[tauri::command]
pub fn get_platform() -> String {
    #[cfg(target_os = "ios")]
    return "ios".to_string();

    #[cfg(target_os = "android")]
    return "android".to_string();

    #[cfg(not(any(target_os = "ios", target_os = "android")))]
    return "desktop".to_string();
}

/// Triggers native haptic feedback.
/// Types: "light", "medium", "heavy", "success", "warning", "error", "selection"
#[tauri::command]
pub fn haptic_feedback(app: AppHandle, feedback_type: String) -> Result<(), String> {
    use tauri_plugin_haptics::HapticsExt;

    match feedback_type.as_str() {
        "light" => app
            .haptics()
            .impact(tauri_plugin_haptics::ImpactFeedbackStyle::Light)
            .map_err(|e| e.to_string()),
        "medium" => app
            .haptics()
            .impact(tauri_plugin_haptics::ImpactFeedbackStyle::Medium)
            .map_err(|e| e.to_string()),
        "heavy" => app
            .haptics()
            .impact(tauri_plugin_haptics::ImpactFeedbackStyle::Heavy)
            .map_err(|e| e.to_string()),
        "success" => app
            .haptics()
            .notification(tauri_plugin_haptics::NotificationFeedbackType::Success)
            .map_err(|e| e.to_string()),
        "warning" => app
            .haptics()
            .notification(tauri_plugin_haptics::NotificationFeedbackType::Warning)
            .map_err(|e| e.to_string()),
        "error" => app
            .haptics()
            .notification(tauri_plugin_haptics::NotificationFeedbackType::Error)
            .map_err(|e| e.to_string()),
        "selection" => app
            .haptics()
            .selection()
            .map_err(|e| e.to_string()),
        _ => Ok(()),
    }
}

/// Sends a native OS notification.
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

/// Prompts biometric authentication (FaceID/TouchID/Fingerprint).
#[tauri::command]
pub async fn authenticate_biometric(app: AppHandle) -> Result<bool, String> {
    use tauri_plugin_biometric::BiometricExt;

    let result = app
        .biometric()
        .authenticate("Unlock Flint".to_string(), None)
        .await;

    Ok(result.is_ok())
}
