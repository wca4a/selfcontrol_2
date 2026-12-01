# Design

## Existing visual system

The upstream Base.lproj preference views use native AppKit checkboxes, rounded buttons, system fonts, and ordinary form labels. Keep that visual language, following the user's confirmation.

## Schedule settings

A native Mac window contains a recurring-block checkbox, weekday toggles, start/end time pickers, a time-zone selector, and a scrollable sites list. A status sentence explains whether the schedule is editable, armed, or locked until a specific time. Save and Reload actions are grouped at the bottom. All settings use system appearance and support both light and dark mode.

## Interaction

Load authoritative settings from the daemon. Disable editing while loading, saving, or locked. Keep text selectable for inspection while locked. Preserve unsaved edits while refreshing the lock status. Display validation and service errors inline. A saved schedule that starts immediately must explain that it will lock as soon as it is saved.
