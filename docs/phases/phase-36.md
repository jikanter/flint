# Phase 36 - High Level UX Enhancements

This phase is different from phase 30-35 as they contain high level UX specs that need to be fixed
pre-launch.

Note: All features should be tested on desktop, mobile, and web. If there are any deviations in codebase
between those platforms, specific tests should be written.

## Channel reordering

As a User, I should be able to re-order my channels. This includes

- Create the infrastructure for channel folders and organization
- Implement simple, top-to-bottom channel reordering according with drag and drop targets
- Highlight drop target between channels when a user drags a channel over the location
- Place the channel in the location of the current drop target

## Message snapping

Given I am a User, when I submit a message, then the sent messages box should snap visually to the most recent message.
Current state: The new message appends to the bottom of the box, but the box does not snap visually to the most recent
message.


