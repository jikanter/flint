use std::sync::Mutex;

use tauri::{
    image::Image,
    menu::{CheckMenuItem, Menu, MenuItem, PredefinedMenuItem},
    tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent},
    AppHandle, Emitter, Manager,
};
use tauri_plugin_autostart::ManagerExt;

/// Holds references to status check menu items so we can toggle them from event handlers.
pub struct StatusMenuItems {
    pub online: CheckMenuItem<tauri::Wry>,
    pub idle: CheckMenuItem<tauri::Wry>,
    pub dnd: CheckMenuItem<tauri::Wry>,
}

/// Wraps StatusMenuItems in a Mutex for thread-safe access via Tauri's managed state.
pub struct StatusMenuState(pub Mutex<StatusMenuItems>);

pub fn create_tray(app: &AppHandle) -> tauri::Result<()> {
    let show_i = MenuItem::with_id(app, "show", "Show Flint", true, None::<&str>)?;
    let separator = PredefinedMenuItem::separator(app)?;
    let status_online =
        CheckMenuItem::with_id(app, "status_online", "Online", true, true, None::<&str>)?;
    let status_idle =
        CheckMenuItem::with_id(app, "status_idle", "Idle", true, false, None::<&str>)?;
    let status_dnd = CheckMenuItem::with_id(
        app,
        "status_dnd",
        "Do Not Disturb",
        true,
        false,
        None::<&str>,
    )?;
    let separator2 = PredefinedMenuItem::separator(app)?;
    let autolaunch = app.autolaunch();
    let is_enabled = autolaunch.is_enabled().unwrap_or(false);
    let autostart_i = CheckMenuItem::with_id(
        app,
        "autostart",
        "Launch on Startup",
        true,
        is_enabled,
        None::<&str>,
    )?;
    let update_i =
        MenuItem::with_id(app, "check_update", "Check for Updates...", true, None::<&str>)?;
    let separator3 = PredefinedMenuItem::separator(app)?;
    let quit_i = MenuItem::with_id(app, "quit", "Quit Flint", true, None::<&str>)?;

    let menu = Menu::with_items(
        app,
        &[
            &show_i,
            &separator,
            &status_online,
            &status_idle,
            &status_dnd,
            &separator2,
            &autostart_i,
            &update_i,
            &separator3,
            &quit_i,
        ],
    )?;

    // Store check menu item references in managed state for later access
    app.manage(StatusMenuState(Mutex::new(StatusMenuItems {
        online: status_online,
        idle: status_idle,
        dnd: status_dnd,
    })));

    let tray_icon = Image::from_path("icons/tray-default.png")
        .unwrap_or_else(|_| app.default_window_icon().unwrap().clone());

    TrayIconBuilder::with_id("main")
        .icon(tray_icon)
        .tooltip("Flint")
        .menu(&menu)
        .show_menu_on_left_click(false)
        .on_menu_event(|app, event| match event.id.as_ref() {
            "show" => show_window(app),
            "status_online" | "status_idle" | "status_dnd" => {
                update_status_checks(app, event.id.as_ref());
                // Emit status change to WebView so desktop bridge can update server
                let status = match event.id.as_ref() {
                    "status_online" => "online",
                    "status_idle" => "idle",
                    "status_dnd" => "dnd",
                    _ => "online",
                };
                log::info!("Status changed: {}", status);
                if let Some(window) = app.get_webview_window("main") {
                    let _ = window.emit("tray-status-changed", status);
                }
            }
            "autostart" => {
                let autolaunch = app.autolaunch();
                let currently_enabled = autolaunch.is_enabled().unwrap_or(false);
                if currently_enabled {
                    let _ = autolaunch.disable();
                } else {
                    let _ = autolaunch.enable();
                }
            }
            "check_update" => {
                let _ = app.emit("check-for-updates", ());
            }
            "quit" => app.exit(0),
            _ => {}
        })
        .on_tray_icon_event(|tray: &tauri::tray::TrayIcon, event| {
            if let TrayIconEvent::Click {
                button: MouseButton::Left,
                button_state: MouseButtonState::Up,
                ..
            } = event
            {
                show_window(tray.app_handle());
            }
        })
        .build(app)?;

    Ok(())
}

fn show_window(app: &AppHandle) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.unminimize();
        let _ = window.show();
        let _ = window.set_focus();
    }
}

fn update_status_checks(app: &AppHandle, selected_id: &str) {
    if let Some(state) = app.try_state::<StatusMenuState>() {
        if let Ok(items) = state.0.lock() {
            let _ = items.online.set_checked(selected_id == "status_online");
            let _ = items.idle.set_checked(selected_id == "status_idle");
            let _ = items.dnd.set_checked(selected_id == "status_dnd");
        }
    }
}
