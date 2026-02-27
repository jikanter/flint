/**
 * KeyboardShortcuts hook — Global keyboard shortcut handler for Flint.
 * Bindings:
 *   Cmd/Ctrl+K  → open quick switcher
 *   Esc         → close modals / mark channel read
 *   Up (empty)  → edit last own message
 *   ?           → toggle shortcuts help (when not focused in input)
 */
const KeyboardShortcuts = {
  mounted() {
    this._handler = (e) => {
      // Skip when user is typing in an input, textarea, or contenteditable
      const tag = e.target.tagName;
      const isEditable = e.target.isContentEditable;
      const isInput = tag === "INPUT" || tag === "TEXTAREA" || isEditable;

      // Cmd/Ctrl+K — Quick Switcher (always active)
      if ((e.metaKey || e.ctrlKey) && e.key === "k") {
        e.preventDefault();
        this.pushEvent("toggle_quick_switcher", {});
        return;
      }

      // Esc — close modals or mark channel read
      if (e.key === "Escape") {
        this.pushEvent("escape_pressed", {});
        return;
      }

      // Skip remaining shortcuts when in input
      if (isInput) {
        // Up arrow in empty input → edit last message
        if (e.key === "ArrowUp" && tag === "INPUT") {
          const input = e.target;
          if (input.value === "" && input.name && input.name.includes("content")) {
            e.preventDefault();
            this.pushEvent("edit_last_message", {});
          }
        }
        return;
      }

      // ? → toggle shortcuts help modal
      if (e.key === "?" && !e.ctrlKey && !e.metaKey) {
        this.pushEvent("toggle_shortcuts_help", {});
        return;
      }
    };

    document.addEventListener("keydown", this._handler);
  },

  destroyed() {
    document.removeEventListener("keydown", this._handler);
  }
};

export default KeyboardShortcuts;
