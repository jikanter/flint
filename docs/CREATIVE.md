# Design Best Practices

Guidelines for maintaining Flint's visual identity and producing high-quality frontend work across all phases. Brand collateral lives in `assets/brand/`.

### Brand Foundation

| Token | Value | Usage |
|---|---|---|
| Ember Orange | `#E8613C` / `oklch(60% 0.19 30)` | Primary accent, CTAs, active states, notifications |
| Server BG | `#1A1614` | Deepest surface (server sidebar) |
| Channel BG | `#231F1D` | Mid surface (channel sidebar) |
| Chat BG | `#2A2422` | Main content area |
| Input BG | `#3D3633` | Input fields, elevated surfaces |
| Hover | `#4A4340` | Interactive hover states |
| Text | `#F5EDE6` | Primary body text (warm white, never pure #FFF) |
| Muted | `#A09890` | Secondary text, timestamps, placeholders |
| Green | `#43B581` | Online status, success states, voice speaking |

### Typography

- **Display:** Instrument Serif (self-hosted woff2) — headlines, hero text, brand moments. Use `font-family-display`.
- **Body:** DM Sans (self-hosted woff2, variable weight 100-900) — all UI text, inputs, labels. Use `font-family-sans`.
- Never fall back to generic system fonts (Inter, Roboto, Arial) in visible UI. The self-hosted fonts define Flint's character.
- Pair Instrument Serif italics sparingly for editorial warmth (empty states, onboarding copy).

### Color & Theme Rules

- **Warm-dark only.** No light theme. Every surface should feel like firelight, not fluorescent.
- **Ember orange is the sole accent.** Resist introducing second accent colors. The constraint is the identity — one dominant color with warm neutrals creates more cohesion than a scattered palette.
- **Never use pure black (`#000`) or pure white (`#FFF`).** All darks carry a subtle warm undertone (hue ~50 in oklch). All lights lean warm-white (`#F5EDE6`, `#FAF5F0`).
- Use CSS custom properties from `app.css` (`--color-flint-*`) rather than hardcoding hex values. This keeps the palette maintainable and consistent.

### Motion & Animation

- **Restraint over spectacle.** Flint's personality is "campfire host" — confident, warm, not loud. Animations should feel organic and unhurried.
- **Entry animations:** Use `fadeUp` (0.8s ease-out) for page/section reveals. Stagger with `animation-delay` for orchestrated loads, not simultaneous pops.
- **Scroll reveals:** `reveal` + `visible` classes with IntersectionObserver (already in `app.js`). Use for landing page and onboarding flows.
- **Micro-interactions:** Keep transitions 150-300ms. Hover states, button presses, and toggles should feel snappy, not sluggish.
- **Signature animations:** `pulse-glow` (ember orange box-shadow) for loading states and brand moments. `voice-speaking-pulse` (green) for voice activity. These are Flint-specific — don't replace them with generic spinners.
- **CSS-first.** Prefer CSS animations/transitions over JS-driven animation. Reserve JS animation for complex orchestration only.

### Spatial Composition & Layout

- **Three-panel architecture** is the core app layout: server list (narrow) / channel sidebar / main content. Respect this hierarchy — the main content area should always feel like the destination.
- **Generous padding** inside panels. Chat messages, member lists, and modals should breathe. Dense information does not mean cramped whitespace.
- **Consistent radius:** `0.25rem` for fields/selectors, `0.5rem` for boxes/cards (set via daisyUI theme tokens `--radius-field`, `--radius-box`).
- **Mobile:** Panels collapse to single-view with swipe navigation (Phase 19). Touch targets minimum 44px. Input font-size forced to 16px to prevent iOS zoom.
- **Safe areas:** Respect `env(safe-area-inset-*)` for notched devices on the message input.

### Backgrounds & Atmosphere

- **Radial ember glow** for hero/landing sections: `radial-gradient(circle, rgba(232, 97, 60, 0.12) 0%, ... transparent 70%)`. This is Flint's atmospheric signature.
- **Layered surfaces** create depth without borders. The server/channel/chat BG progression (`#1A1614` / `#231F1D` / `#2A2422`) gives natural separation.
- Use subtle `box-shadow` or `border` (`1px`, as set by `--border`) for elevation, not dramatic drop shadows.
- **Shimmer skeletons** for loading states use the Flint surface gradient (`#231F1D` / `#3D3633` / `#231F1D`), not generic gray.

### Component Patterns

- **Modals:** Use daisyUI `modal` with Flint theme tokens. Darken backdrop. Keep modal content focused — one action per modal.
- **Buttons:** Ember orange for primary actions. Neutral (`flint-hover`) for secondary. Ghost/text for tertiary. Never use blurple, teal, or other non-brand accent colors.
- **Inputs:** `flint-input` background, `flint-text` color, `flint-muted` placeholder. Focus ring in ember orange.
- **Badges/pills:** Unread dots are white. Mention counts are ember-filled red pills. Online dots are `flint-green`.
- **Tooltips & popovers:** Surface color one step lighter than parent. Keep them compact.

### What to Avoid

- **Generic AI aesthetics:** No purple gradients on white backgrounds, no Inter/Roboto, no evenly-distributed rainbow palettes. Every surface should feel like Flint, not a template.
- **Overengineered animation:** No parallax scrolling in the app shell, no 3D transforms on chat messages, no particle effects. Save elaboration for the landing page and onboarding.
- **Inconsistent spacing:** Use Tailwind's spacing scale consistently. Don't mix `p-2` and `p-[9px]` arbitrarily.
- **Breaking the warm palette:** If a new feature needs a color (e.g., a status indicator), derive it from the existing token set or justify the addition explicitly.
- **Light-on-light or dark-on-dark contrast failures.** Always verify text meets WCAG AA contrast (4.5:1 for body text, 3:1 for large text) against its background.
