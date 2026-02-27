# Flint Roadmap

**Last updated:** 2026-02-26

Phases 1-29: DONE. See [CHANGELOG.md](CHANGELOG.md).
Gap analysis: [COMPETITIVE_ANALYSIS.md](COMPETITIVE_ANALYSIS.md).

---

## Competitive Readiness (vs. Discord)

| Domain | Score | Status |
|--------|-------|--------|
| Core Messaging UX | **6/10** | Functional but unpolished |
| Voice/Video | **8/10** | Genuinely competitive SFU stack |
| Trust & Safety | **6/10** | Rate limiting, moderation, 2FA, automod, anti-raid |
| Monetization & Growth | **1/10** | Zero functioning revenue streams |
| Developer Platform | **0.5/10** | Zero external developer surface area |
| Community Engagement | **3/10** | Missing engagement layer and self-expression |

**Feature parity: ~90 features implemented, ~117 missing (43% parity)**

---

## Phase Dependency Graph

```
Phase 30 (Safety) ─── DONE ✓
  ├── Phase 31 (UX Parity)        [parallel with 30]
  ├── Phase 32 (Revenue & Growth)  [after 30]
  │     └── Phase 33 (Engagement)  [after 32A infrastructure]
  ├── Phase 34 (Developer Platform)[after 30 + 32A]
  └── Phase 35 (Enterprise Safety) [after 30 + 34]
Phase 36 (Ux) --- Pre-Launch UX updates [after 30-36]

```

## Shared Infrastructure (build once, used across phases)

| Component | Phase | Used By |
|-----------|-------|---------|
| Oban job queue | 32A.1 | Email, webhooks, push, digests, moderation, insights |
| S3 storage | 32A.3 | Uploads, avatars, banners, stickers, emoji |
| Audit log | 30B.7 | All mod actions, appeals, transparency reports |
| Feature gate | 32B.8 | Pro limits, creator tiers, cosmetics |
| Notification dispatch | 32A.5 | Push, email, in-app — all notification types |

---

## Phases

| Phase | Name | Status | Spec |
|-------|------|--------|------|
| 1-29 | Core Platform | **DONE** | [CHANGELOG.md](CHANGELOG.md) |
| 30 | Safety & Moderation | **DONE** | [phase-30.md](phases/phase-30.md) |
| 31 | Core UX Parity | **IN PROGRESS** | [phase-31.md](phases/phase-31.md) |
| 32 | Revenue & Growth | TODO | [phase-32.md](phases/phase-32.md) |
| 33 | Engagement Layer | TODO | [phase-33.md](phases/phase-33.md) |
| 34 | Developer Platform | TODO | [phase-34.md](phases/phase-34.md) |
| 35 | Advanced Safety & Enterprise | TODO | [phase-35.md](phases/phase-35.md) |
| 36 | Pre-launch Ux Updates | TODO | [phase-36.md](phases/phase-36.md) |

---

## Backlog (Unprioritized)

- Animated loading screen (campfire/burning ember animation)
- Reusable brand components and design system
- Embedded activities (Watch Together, games)
- Animated emoji (premium gate)
- A/B testing / experimentation framework
- Spatial / 3D audio for voice channels
- End-to-end encryption (Signal protocol)
- Message bookmarks / saved messages

---

## Brand Collateral

Assets in `assets/brand/`:
- `flint-brand-identity-v2.html` — visual identity spec
- `flint-brand-analysis-and-gtm.md` — brand narrative, positioning
- `flint-campaign-playbook.md` — marketing campaign guidelines
- `flint-conquest-playbook.md` — competitive strategy
