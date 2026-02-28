# Phase 36 - UX enhancements and fixes

Note: All features should be testable on desktop, mobile, and web. If there are any deviations in codebase
between those platforms, specific tests should be written for that platform only.

## Better demos
- [ ] Better use of showboat to demo sprints

## Chat and Channel Ux

- [ ] Message box snapping issue. Given I am a User, when I submit a message, then the sent messages box should snap visually to the most recent message.
Current state: The new message appends to the bottom of the box, but the box does not snap visually to the most recent
message. Some parts of this
- [ ] In some cases, channel welcome persists below the chat content

## Intelligent Notification

Intelligent notifications according to best practices for desktop, mobile, and web. Validate that the current behavior
is intelligent, changing logic as necessary

- Note: 32A.5: Web Push notifications should have handled the underlying infrastructure for much of this. (see [phase-32.md])
- [ ] Notification on a per-channel basis (always, when i am '@mentioned', never)
- [ ] Presence-based notification patterns (user is present but window is not focused vs user is present and window is focused)
- [ ] Prompt the user to allow for notifications on web once, persist preferences
- [ ] Opt-in and notification center handling for iOS and Android.
- [ ] Notification center work if necessary (and not supported by Tauri v2) for Windows and OSX
- [ ] Multiple installations (web and desktop running) and notification qualifies - only send notification on one channel.
- [ ] @mentions don't trigger notifications

## Ux issues from tests

- [ ] Gif box disappears when trying to share gif
- [ ] Slash commands do not exist
- [ ] /help slash command should show which slash commands are enabled in the channel.
- [ ] Onboarding experience - Session persistance
- [ ] Restyle server name field - text a bit bigger, center aligned to save button
- [ ] Fix server copy field button - content does not land in buffer


## Documentation

- [ ] Developer documentation - How to create a dev build
- [ ] Documentation consolidation -

## Platform-specific changes

- [ ] Share-with on iOS (allow for content to be shared into Flint)
- [ ] Share-with analog on Android
