# SelfControl Schedule

A personal macOS fork with a recurring weekly website block. Choose weekdays, a start time, an end time, a time zone, and website domains. The same time window applies on each selected day. Earlier end times continue into the following day.

During an active scheduled window, the enable switch, weekdays, time zone, times, and website list are locked. The privileged service rejects changes as well as disabling the controls. Outside blocked hours, use the interface to tune or disable the schedule.

## Open and configure

The tested app is installed at `/Applications/SelfControl Schedule.app`, and its background service is installed. Open the app, tune the settings, enable recurring blocks, and click **Save Schedule**. The schedule was left disabled after the live test.

For a fresh installation from source, open `build/SelfControl Schedule.app`, click **Install Background Service…**, and complete the macOS administrator prompt. Installation alone does not enable a block.

Saving an enabled schedule during its selected hours starts the block and locks its settings immediately. Check the times and website list before saving. The app shows the saved lock end and next start. Use **SelfControl → Schedule…** to reopen the editor.

The background service runs independently of the app and is registered to start at boot. After waking or restarting inside a blocked window, it applies the remaining window. Times use the saved time zone rather than following travel or system time-zone changes. Daylight-saving changes use local calendar times; missing times advance to the next valid time and ambiguous end times use the last occurrence.

The installer uses an ad-hoc local signature and a root-owned list of exact approved client code signatures, so an Apple developer certificate is unnecessary. This build has its own launchd service, saved settings, firewall anchor, and hosts-file markers. Do not run it concurrently with upstream SelfControl, whose recovery routines may replace shared system files.

## Development

Requires a Mac, Xcode with command-line tools, and CocoaPods. The build script targets macOS 12 or newer and the current Mac's architecture.

```sh
bash scripts/test-schedule.sh
bash scripts/build-local.sh
bash scripts/test-local-package.sh
```

Build output: `build/SelfControl Schedule.app`. Xcode output: `build/build.log`.

The personal build omits remote telemetry and the upstream update feed. The bundled installer copies the helper into `/Library/PrivilegedHelperTools`, registers `/Library/LaunchDaemons/org.selfcontrolapp.schedule.selfcontrold.plist`, and stores the schedule and approved client signatures under `/Library/Application Support/SelfControl Schedule`.

Before rebuilding an installed version, disable its schedule outside blocked hours and keep the old app available. Rebuilding changes its approved code signature. Open the new version and reinstall the service to approve that build. The installer refuses replacement while the recurring schedule is enabled.

Source repository: [wca4a/selfcontrol_2](https://github.com/wca4a/selfcontrol_2), forked from SelfControlApp/selfcontrol.

## Validation and remaining verification

The native app builds and its code signature verifies. The automated schedule checks exercise actual calendar and persistence code with temporary storage and a fake blocking engine. They cover exact boundaries, selected weekdays, overnight blocks, daylight-saving transitions, pinned commitments, rejected active-window changes, and restart restoration. Package checks verify the signatures used by the installer and its plist parsing.

Live installation and a scheduled two-minute block were verified on November 15, 2026. The block started with the app closed, blocked both normal and direct-IP requests to the test site, rejected five attempts to weaken the active block, and automatically released afterward. An unrelated control site remained reachable. The original disabled schedule was restored, and the hosts and firewall configuration files exactly matched their pre-test contents. See [LIVE-TEST.md](LIVE-TEST.md) for observations and evidence.

Reboot/wake recovery has not been tested live. Automated unit tests do not modify firewall rules, hosts files, or system settings.

To run that verification, use a disposable domain such as `example.com`, choose a short window ending a few minutes later, and save it during that window. Verify the site is blocked, schedule changes are rejected, the block continues after closing the app, and the site and settings unlock at the saved end. A separate reboot/wake trial should use another short window. Disable the schedule outside that window when finished.

The signed CLI supports `schedule-status`, `schedule-set /path/to/configuration.json`, and `schedule-end ISO8601-date`. These use the same authenticated daemon API as the editor and cannot bypass its active-window lock.
