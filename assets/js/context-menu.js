/**
 * ContextMenu hook — Captures right-click on elements with
 * data-context-type and data-context-id attributes.
 * Pushes show_context_menu event with type, id, and coordinates.
 */
const ContextMenu = {
  mounted() {
    this._contextHandler = (e) => {
      const trigger = e.target.closest("[data-context-type]");
      if (!trigger) return;

      e.preventDefault();
      this.pushEvent("show_context_menu", {
        type: trigger.dataset.contextType,
        id: trigger.dataset.contextId,
        x: e.clientX,
        y: e.clientY,
      });
    };

    this._dismissHandler = (e) => {
      // Close context menu on any click or escape
      if (e.type === "click" || (e.type === "keydown" && e.key === "Escape")) {
        this.pushEvent("close_context_menu", {});
      }
    };

    this.el.addEventListener("contextmenu", this._contextHandler);
    document.addEventListener("click", this._dismissHandler);
    document.addEventListener("keydown", this._dismissHandler);
  },

  destroyed() {
    this.el.removeEventListener("contextmenu", this._contextHandler);
    document.removeEventListener("click", this._dismissHandler);
    document.removeEventListener("keydown", this._dismissHandler);
  }
};

export default ContextMenu;
