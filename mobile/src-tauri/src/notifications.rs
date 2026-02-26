use tauri::AppHandle;
use tauri_plugin_notification::NotificationExt;

/// Requests permission and retrieves the push notification device token.
/// Returns the token string for APNs (iOS) or FCM (Android).
#[tauri::command]
pub async fn get_push_token(app: AppHandle) -> Result<String, String> {
    // Request notification permission
    let _permission = app
        .notification()
        .request_permission()
        .await
        .map_err(|e| e.to_string())?;

    // The actual push token retrieval depends on the platform plugin
    // implementation. For now, we request permission and return a
    // placeholder that will be replaced with the real token once
    // the platform-specific notification plugin callbacks are wired.
    //
    // On iOS: APNs token via didRegisterForRemoteNotificationsWithDeviceToken
    // On Android: FCM token via FirebaseMessagingService.onNewToken
    //
    // The mobile bridge handles the actual token forwarding to the server.
    Err("Push token retrieval requires platform-specific setup. See docs/plans/2026-02-26-mobile-spec.md".to_string())
}
