import { Editor } from "@tiptap/core"
import StarterKit from "@tiptap/starter-kit"
import Placeholder from "@tiptap/extension-placeholder"
import Mention from "@tiptap/extension-mention"
import tippy from "tippy.js"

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

// Mention suggestion popup renderer
function mentionSuggestion(getMembers, setActive) {
  return {
    items: ({ query }) => {
      return getMembers()
        .filter(m => m.username.toLowerCase().includes(query.toLowerCase()))
        .slice(0, 8)
    },
    render: () => {
      let popup, component

      return {
        onStart: (props) => {
          setActive(true)
          component = document.createElement("div")
          component.classList.add("mention-suggestion")
          renderItems(component, props)

          popup = tippy("body", {
            getReferenceClientRect: props.clientRect,
            appendTo: () => document.body,
            content: component,
            showOnCreate: true,
            interactive: true,
            trigger: "manual",
            placement: "top-start",
          })[0]
        },

        onUpdate: (props) => {
          renderItems(component, props)
          if (popup) popup.setProps({ getReferenceClientRect: props.clientRect })
        },

        onKeyDown: (props) => {
          if (props.event.key === "Escape") {
            if (popup) popup.hide()
            return true
          }
          return handleKeyDown(component, props)
        },

        onExit: () => {
          setActive(false)
          if (popup) popup.destroy()
        },
      }
    },
  }
}

function renderItems(container, props) {
  container.innerHTML = ""
  if (props.items.length === 0) {
    const empty = document.createElement("div")
    empty.classList.add("mention-suggestion-item")
    empty.style.opacity = "0.5"
    empty.textContent = "No matches"
    container.appendChild(empty)
    return
  }
  props.items.forEach((item, index) => {
    const el = document.createElement("div")
    el.classList.add("mention-suggestion-item")
    if (index === (props.selectedIndex ?? 0)) el.classList.add("is-selected")

    const initial = (item.username || "?").charAt(0).toUpperCase()
    const avatarHtml = item.avatar_url
      ? `<img src="${item.avatar_url}" alt="" />`
      : initial

    el.innerHTML = `
      <div class="avatar">${avatarHtml}</div>
      <span style="color: ${item.role_color}">${item.username}</span>
      <span class="online-dot ${item.online ? 'online' : 'offline'}"></span>
    `
    el.addEventListener("click", () => props.command({ id: item.id, label: item.username }))
    container.appendChild(el)
  })
}

function handleKeyDown(container, props) {
  const items = container.querySelectorAll(".mention-suggestion-item:not([style*='opacity'])")
  if (items.length === 0) return false
  let selected = Array.from(items).findIndex(el => el.classList.contains("is-selected"))

  if (props.event.key === "ArrowDown") {
    selected = (selected + 1) % items.length
    items.forEach((el, i) => el.classList.toggle("is-selected", i === selected))
    return true
  }
  if (props.event.key === "ArrowUp") {
    selected = (selected - 1 + items.length) % items.length
    items.forEach((el, i) => el.classList.toggle("is-selected", i === selected))
    return true
  }
  if (props.event.key === "Enter") {
    if (props.items[selected]) {
      props.command({ id: props.items[selected].id, label: props.items[selected].username })
    }
    return true
  }
  return false
}

const RichEditor = {
  mounted() {
    const hiddenInput = this.el.querySelector("input[name='message[content]']")
    const editorContainer = this.el.querySelector("[data-rich-editor]")
    const placeholder = editorContainer.dataset.placeholder || "Message..."
    this._members = JSON.parse(this.el.dataset.members || "[]")
    this._mentionActive = false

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
        Mention.configure({
          HTMLAttributes: { class: "mention" },
          renderHTML: ({ node }) => {
            const member = this._members.find(m => m.id === node.attrs.id)
            const color = member?.role_color || "#F5EDE6"
            return [
              "span",
              {
                class: "mention",
                style: `background-color: ${color}20; color: ${color}`,
                "data-mention": node.attrs.id,
              },
              `@${node.attrs.label ?? node.attrs.id}`,
            ]
          },
          suggestion: mentionSuggestion(() => this._members, (v) => { this._mentionActive = v }),
        }),
      ],
      editorProps: {
        attributes: {
          class: "outline-none flex-1 py-3 text-flint-text min-h-[1.5rem] max-h-40 overflow-y-auto break-words",
        },
        handleKeyDown: (view, event) => {
          // Enter submits, Shift+Enter inserts newline
          // Don't intercept if mention popup is active
          if (event.key === "Enter" && !event.shiftKey) {
            // Don't submit if mention suggestion popup is active
            if (this._mentionActive) return false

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
    // Re-parse members data when LiveView re-renders (member joins/leaves/role changes)
    // data-members lives on the form (hook root), not the ignored editor div
    this._members = JSON.parse(this.el.dataset.members || "[]")
  },

  destroyed() {
    if (this.editor) this.editor.destroy()
  },
}

export default RichEditor
