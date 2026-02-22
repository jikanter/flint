# Flint Alpha Launch — Campaign Playbook

## Campaign: "Be One of the First Fires"

### Positioning
**One-liner:** The communication platform where creators earn from their communities — not the other way around.

**Core tension:** You built the audience. Someone else collects the check. Flint fixes that.

---

## Landing Page Architecture

| Section | Purpose | Conversion lever |
|---------|---------|-----------------|
| Hero | Emotional hook + CTA | "Your community. Your *revenue*." — immediate value prop |
| Problem | Agitate pain points | 3 cards: Discord can't pay you / Frankenstack / Noise |
| Features | Show the fix | Monetization (highlight), Chat & Voice, Intentional design |
| Waitlist form | Capture + qualify leads | Name, email, creator type, community size, pain point |
| Post-signup | Viral loop | Share on X + copy link |

### Form Strategy
The form intentionally qualifies leads beyond email capture:
- **Creator type** → segments for personalized onboarding
- **Community size** → prioritizes invite waves (sweet spot: 500–5K)
- **"What's broken" textarea** → customer development gold; informs roadmap

---

## Distribution Channels (Owned, $0 Budget)

### 1. Twitter/X (Primary)
**Audience:** Creator economy, indie hackers, community builders

**Content cadence (pre-launch, 2–3 weeks):**
- **Week 1:** Problem-awareness posts (no product mention)
  - "Hot take: Discord makes billions off creator communities. Creators make $0 from Discord."
  - "The creator monetization stack is broken: Patreon for billing, Discord for chat, Stripe for tips. 3 dashboards. 3 billing relationships. 0 integration."
- **Week 2:** Tease the solution
  - "Building something for creators who are tired of duct-taping their community + revenue stack together. More soon."
  - Behind-the-scenes dev screenshots (voice chat, presence indicators)
- **Week 3:** Launch the waitlist
  - "Flint is live (alpha waitlist). One platform. Chat, voice, and monetization — all native. Be one of the first fires 🔥 [link]"

**Post-launch cadence:**
- Weekly build-in-public updates
- Creator pain point threads (engagement bait → link to waitlist)
- Retweet/engage early signups sharing the waitlist

### 2. Reddit
**Target subs:** r/Entrepreneur, r/creatoreconomy, r/discordapp, r/SaaS, r/indiehackers

**Approach:** Value-first posts, not promos. Lead with the problem, mention Flint only in comments or follow-ups. Reddit hates overt self-promotion.

### 3. Indie Hackers
- Launch post with transparent metrics (signups, stack, decisions)
- Build-in-public log with milestones

### 4. Direct Creator Outreach (10–20 targets)
Identify mid-tier creators (1K–50K followers) who:
- Actively complain about Discord monetization
- Run paid communities on Patreon + Discord combo
- Are vocal about creator tools

**Outreach template:**
> Hey [name] — saw your post about [specific pain point]. I'm building Flint, a communication platform with native creator monetization (paid channels, subs, tips — no Patreon/Stripe duct tape). Would love your early feedback if you're open to it. No pitch, just want to build something creators actually want.

---

## Key Metrics to Track

| Metric | Tool | Target (first 30 days) |
|--------|------|----------------------|
| Waitlist signups | Form backend | 500 |
| Signup → share rate | Post-signup tracking | 15% |
| Creator type breakdown | Form data | Balanced across 3+ types |
| Traffic sources | UTM params | Identify top 2 channels |
| "What's broken" responses | Form data | 60%+ fill rate |

---

## Post-Signup Nurture Sequence

**Email 1 (immediate):** Welcome + your position on the waitlist + "here's what we're building" one-pager

**Email 2 (day 3):** "The creator monetization problem" — expanded version of the landing page problem section. Positions Flint as the inevitable solution.

**Email 3 (day 7):** Build-in-public update. Show progress. Make them feel invested.

**Email 4 (invite wave):** "Your fire is ready" — alpha access with onboarding guide.

---

## Implementation Checklist

- [ ] Deploy landing page (static hosting — Vercel/Cloudflare Pages)
- [ ] Connect form to backend (Phoenix endpoint or simple Supabase table)
- [ ] Set up UTM parameter tracking for all shared links
- [ ] Write first 5 Twitter/X posts and schedule
- [ ] Draft 3 nurture emails
- [ ] Identify 15 target creators for direct outreach
- [ ] Set up basic analytics (Plausible or Umami — privacy-first)
- [ ] Create Open Graph image for social sharing previews
