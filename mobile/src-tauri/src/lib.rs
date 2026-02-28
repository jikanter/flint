mod commands;
mod notifications;

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    #[allow(unused_mut)]
    let mut builder = tauri::Builder::default()
        .plugin(tauri_plugin_notification::init())
        .plugin(tauri_plugin_deep_link::init())
        .plugin(tauri_plugin_haptics::init())
        .plugin(tauri_plugin_os::init());

    #[cfg(mobile)]
    {
        builder = builder.plugin(tauri_plugin_biometric::init());
    }

    builder
        .invoke_handler(tauri::generate_handler![
            commands::get_platform,
            commands::haptic_feedback,
            commands::send_notification,
            commands::authenticate_biometric,
            commands::activate_audio_session,
            commands::deactivate_audio_session,
            commands::set_badge_count,
            notifications::get_push_token,
        ])
        .setup(|app| {
            log::info!("Flint mobile starting");

            // Deep link handling
            {
                use tauri_plugin_deep_link::DeepLinkExt;

                // Handle deep link if app was launched via one
                if let Ok(Some(urls)) = app.deep_link().get_current() {
                    for url in urls {
                        flint_core::deep_link::handle_deep_link(
                            app.handle(),
                            &url.to_string(),
                        );
                    }
                }

                // Handle deep links when app is already running
                let handle = app.handle().clone();
                app.deep_link().on_open_url(move |event| {
                    for url in event.urls() {
                        flint_core::deep_link::handle_deep_link(
                            &handle,
                            &url.to_string(),
                        );
                    }
                });
            }

            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error while running Flint mobile");
}
