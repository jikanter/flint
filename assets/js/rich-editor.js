import { Editor } from "@tiptap/core"
import StarterKit from "@tiptap/starter-kit"
import Placeholder from "@tiptap/extension-placeholder"

// Serialize TipTap editor content to markdown string
function toMarkdown(doc) {
  let out = ""
  doc.content.forEach((node, _offset, index) => {
    if (index > 0 && node.type.name !== "listItem") out += "\n"
    out += serializeNode(node)
  })
  return out.trim()
}

function serializeNode(node) {
  switch (node.type.name) {
    case "paragraph":
      return serializeInline(node) + "\n"
    case "codeBlock":
      return "```\n" + node.textContent + "\n```\n"
    case "blockquote":
      return node.content.content
        .map(child => "> " + serializeInline(child))
        .join("\n") + "\n"
    case "bulletList":
      return node.content.content
        .map(li => "- " + serializeInline(li.content.content[0]))
        .join("\n") + "\n"
    case "orderedList":
      return node.content.content
        .map((li, i) => `${i + 1}. ` + serializeInline(li.content.content[0]))
        .join("\n") + "\n"
    case "listItem":
      return serializeInline(node.content.content[0])
    default:
      return node.textContent
  }
}

function serializeInline(node) {
  if (!node.content) return ""
  let result = ""
  node.content.forEach(child => {
    let text = child.text || ""
    if (child.type.name === "mention") {
      result += `@${child.attrs.id}`
      return
    }
    if (child.marks) {
      child.marks.forEach(mark => {
        switch (mark.type.name) {
          case "bold": text = `**${text}**`; break
          case "italic": text = `*${text}*`; break
          case "strike": text = `~~${text}~~`; break
          case "code": text = "`" + text + "`"; break
        }
      })
    }
    result += text
  })
  return result
}

const RichEditor = {
  mounted() {
    const hiddenInput = this.el.querySelector("input[name='message[content]']")
    const editorContainer = this.el.querySelector("[data-rich-editor]")
    const placeholder = editorContainer.dataset.placeholder || "Message..."

    this.editor = new Editor({
      element: editorContainer,
      extensions: [
        StarterKit.configure({
          heading: false,
          horizontalRule: false,
          dropcursor: false,
          gapcursor: false,
        }),
        Placeholder.configure({ placeholder }),
      ],
      editorProps: {
        attributes: {
          class: "outline-none flex-1 py-3 text-flint-text min-h-[1.5rem] max-h-40 overflow-y-auto break-words",
        },
        handleKeyDown: (view, event) => {
          // Enter submits, Shift+Enter inserts newline
          if (event.key === "Enter" && !event.shiftKey) {
            event.preventDefault()
            const content = toMarkdown(view.state.doc)
            if (content.trim() === "") return true
            hiddenInput.value = content
            hiddenInput.dispatchEvent(new Event("input", { bubbles: true }))
            this.el.closest("form").requestSubmit()
            return true
          }
          return false
        },
      },
      onUpdate: ({ editor }) => {
        const content = toMarkdown(editor.state.doc)
        hiddenInput.value = content
        // Throttled typing indicator — dispatch keydown on the container
        this.el.dispatchEvent(
          new KeyboardEvent("keydown", { key: "typing", bubbles: true })
        )
      },
    })

    // Handle message_sent: clear editor
    this.handleEvent("message_sent", () => {
      this.editor.commands.clearContent()
      hiddenInput.value = ""
      hiddenInput.dispatchEvent(new Event("input", { bubbles: true }))
    })

    // Handle insert_emoji: insert at cursor
    this.handleEvent("insert_emoji", ({ emoji }) => {
      this.editor.commands.insertContent(emoji)
      this.editor.commands.focus()
    })
  },

  updated() {
    // Prevent LiveView DOM patches from clobbering the editor
  },

  destroyed() {
    if (this.editor) this.editor.destroy()
  },
}

export default RichEditor
