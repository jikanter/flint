use tauri::{AppHandle, Emitter};
use tauri_plugin_global_shortcut::{Code, GlobalShortcutExt, Modifiers, Shortcut, ShortcutState};

pub fn register_shortcuts(app: &AppHandle) -> tauri::Result<()> {
    let ptt_shortcut = Shortcut::new(
        Some(Modifiers::SUPER | Modifiers::SHIFT),
        Code::Space,
    );

    app.global_shortcut()
        .on_shortcut(ptt_shortcut, move |app, _shortcut, event| {
            log::debug!("PTT {:?}", event.state);
            match event.state {
                ShortcutState::Pressed => {
                    let _ = app.emit("ptt-press", ());
                }
                ShortcutState::Released => {
                    let _ = app.emit("ptt-release", ());
                }
            }
        })
        .expect("failed to register PTT shortcut");

    Ok(())
}
