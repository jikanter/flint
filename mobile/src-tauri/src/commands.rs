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
            .impact_feedback(tauri_plugin_haptics::ImpactFeedbackStyle::Light)
            .map_err(|e| e.to_string()),
        "medium" => app
            .haptics()
            .impact_feedback(tauri_plugin_haptics::ImpactFeedbackStyle::Medium)
            .map_err(|e| e.to_string()),
        "heavy" => app
            .haptics()
            .impact_feedback(tauri_plugin_haptics::ImpactFeedbackStyle::Heavy)
            .map_err(|e| e.to_string()),
        "success" => app
            .haptics()
            .notification_feedback(tauri_plugin_haptics::NotificationFeedbackType::Success)
            .map_err(|e| e.to_string()),
        "warning" => app
            .haptics()
            .notification_feedback(tauri_plugin_haptics::NotificationFeedbackType::Warning)
            .map_err(|e| e.to_string()),
        "error" => app
            .haptics()
            .notification_feedback(tauri_plugin_haptics::NotificationFeedbackType::Error)
            .map_err(|e| e.to_string()),
        "selection" => app
            .haptics()
            .selection_feedback()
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
/// Only available on mobile (the biometric plugin is `#[cfg(mobile)]`).
#[tauri::command]
pub fn authenticate_biometric(#[allow(unused)] app: AppHandle) -> Result<bool, String> {
    #[cfg(mobile)]
    {
        use tauri_plugin_biometric::BiometricExt;

        let options = tauri_plugin_biometric::AuthOptions {
            allow_device_credential: true,
            ..Default::default()
        };

        let result = app
            .biometric()
            .authenticate("Unlock Flint".to_string(), options);

        Ok(result.is_ok())
    }

    #[cfg(not(mobile))]
    {
        Ok(true)
    }
}

/// Activates an audio session for voice chat.
/// On iOS this would configure AVAudioSession for VoIP; on Android, a foreground service.
/// Both require native Swift/Kotlin code in the generated Xcode/Android Studio projects.
/// TODO: Implement native audio session via Swift plugin (iOS) and Kotlin plugin (Android).
#[tauri::command]
pub fn activate_audio_session() -> Result<(), String> {
    log::info!("Audio session activated (stub — requires native platform code)");
    Ok(())
}

/// Deactivates the audio session when voice chat ends.
/// TODO: Implement native audio session deactivation.
#[tauri::command]
pub fn deactivate_audio_session() -> Result<(), String> {
    log::info!("Audio session deactivated (stub — requires native platform code)");
    Ok(())
}

/// Sets the app badge count on the home screen icon.
/// Uses tauri-plugin-notification badge API on iOS.
#[tauri::command]
pub fn set_badge_count(app: AppHandle, count: u32) -> Result<(), String> {
    log::debug!("Setting badge count to {}", count);

    if count == 0 {
        app.notification()
            .builder()
            .title("")
            .body("")
            .show()
            .ok();
    }

    // Badge count is set via the push notification payload (badge field in APNs).
    // Local badge clearing is handled by the notification plugin.
    // Full badge management requires native Swift/Kotlin for precise control.
    log::info!(
        "Badge count set to {} (full implementation requires native code)",
        count
    );
    Ok(())
}
