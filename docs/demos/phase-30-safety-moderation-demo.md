# Phase 30: Safety & Moderation

*2026-02-28T20:44:03Z by Showboat 0.6.1*
<!-- showboat-id: 7f95dd01-4329-4ca5-a4ba-9e06df70ab98 -->

Phase 30 implements minimum viable trust & safety for public communities. It covers rate limiting & blocking (30A), moderation tools including AutoMod and audit logging (30B), and account security features like 2FA and anti-raid (30C).

## 30A: Rate Limiting & Blocking
Hammer-based rate limiting enforces per-user per-channel message limits. Blocked users, DM consent policies, and mention spam detection protect users from abuse.

```bash
echo '=== 30A: Rate Limiting & Blocking ===' && ls lib/chat_app_web/plugs/api_rate_limit.ex lib/chat_app/accounts/blocked_user.ex 2>&1 && echo '' && grep -n 'dm_policy' lib/chat_app/accounts/user.ex | head -3
```

```output
=== 30A: Rate Limiting & Blocking ===
lib/chat_app_web/plugs/api_rate_limit.ex
lib/chat_app/accounts/blocked_user.ex

14:    field :dm_policy, :string, default: "everyone"
178:    |> cast(attrs, [:username, :about_me, :avatar_url, :dm_policy, :theme])
185:    |> validate_inclusion(:dm_policy, ~w(everyone server_members nobody))
```

## 30B: Moderation Tools
Moderation context with timeout/mute, AutoMod keyword/regex filtering, immutable audit logging, user reporting with resolution workflow, and bulk message purge.

```bash
echo '=== 30B: Moderation Tools ===' && ls lib/chat_app/moderation/ && echo '' && grep 'def ' lib/chat_app/moderation/automod.ex | head -8
```

```output
=== 30B: Moderation Tools ===
appeal.ex
audit_log.ex
automod_rule.ex
automod.ex
dmca_claim.ex
raid_detector.ex
report.ex
timeout.ex

  def check_message(content, rules) when is_binary(content) do
  def check_message(_, _rules), do: {:ok, :pass}
```

## 30C: Account Security
Two-factor authentication with NimbleTOTP, NSFW channel gating, content scanning, anti-raid mode with join velocity detection, and COPPA age gate with encrypted date of birth.

```bash
echo '=== 30C: Account Security ===' && echo '2FA fields:' && grep -E 'totp_secret|totp_enabled|backup_codes' lib/chat_app/accounts/user.ex && echo '' && echo 'NSFW + slowmode:' && grep -E 'nsfw|slowmode' lib/chat_app/chat/channel.ex | head -4 && echo '' && echo 'Anti-raid:' && grep -E 'anti_raid|raid_mode' lib/chat_app/chat/server.ex | head -3
```

```output
=== 30C: Account Security ===
2FA fields:
    field :totp_secret, :binary, redact: true
    field :totp_enabled, :boolean, default: false
    field :backup_codes, {:array, :string}, default: [], redact: true

NSFW + slowmode:
    field :nsfw, :boolean, default: false
    field :slowmode_seconds, :integer, default: 0
  @slowmode_options [0, 5, 10, 30, 60, 120, 300, 600]
    |> cast(attrs, [:name, :type, :position, :bitrate, :nsfw, :slowmode_seconds, :category_id])

Anti-raid:
    field :anti_raid_enabled, :boolean, default: false
    field :raid_mode_active, :boolean, default: false
      :anti_raid_enabled,
```

```bash
echo 'Content scanner:' && ls lib/chat_app/content_scanner.ex 2>&1 && echo '' && echo 'COPPA age gate:' && grep 'date_of_birth' lib/chat_app/accounts/user.ex | head -2 && echo '' && echo 'Raid detector:' && grep 'def ' lib/chat_app/moderation/raid_detector.ex | head -5
```

```output
Content scanner:
lib/chat_app/content_scanner.ex

COPPA age gate:
    field :date_of_birth, :date, virtual: true

Raid detector:
  def start_link(opts \\ []) do
  def record_join(server_id) do
  def join_count(server_id) do
  def reset(server_id) do
  def init(_opts) do
```

## Summary
Phase 30 delivers a complete trust & safety foundation: Hammer rate limiting, user blocking with DM consent policies, AutoMod with keyword/regex rules, immutable audit logging, user reporting, timeout/mute, 2FA with TOTP + backup codes, NSFW gating, content scanning, anti-raid join velocity detection, and COPPA age gate with encrypted DOB storage.
