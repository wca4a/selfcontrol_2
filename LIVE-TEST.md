# Live installation and schedule test

Tested November 15, 2026, on this Mac. The installed app is `/Applications/SelfControl Schedule.app`; the launchd service is `org.selfcontrolapp.schedule.selfcontrold`.

The test schedule selected Sunday, November 15, 4:26–4:28 p.m. America/New_York, blocking only `example.com`. It was saved before the start, and the app was quit before the scheduled window.

| Check | Observation |
| --- | --- |
| Privileged installation | Administrator-authorized installation succeeded; launchd reported the service running. |
| Before start, app closed | `example.com` returned HTTP 200; daemon reported `Locked: false`, `Enforcing: false`. |
| Automatic scheduled start | Without the app running, daemon entered `Locked: true`, `Enforcing: true`, with a saved end of 21:28 UTC. |
| Website blocking | An ordinary HTTPS request to `example.com` failed with curl exit 7. |
| Firewall blocking | A request with DNS overridden to the previously reachable IP `172.66.147.243` also failed with curl exit 7. |
| Unrelated access | `https://www.iana.org` continued to return HTTP 200. |
| Disable recurring schedule | A real daemon API request was rejected with exit 77 and “Settings are locked until the current block ends.” |
| Shorten block time | A valid schedule with an earlier end was rejected with exit 77. |
| Replace blocked websites | A valid schedule with a different site list was rejected with exit 77. |
| Change selected weekdays | A valid schedule removing the active day was rejected with exit 77. |
| Direct block-end update | The separate block-end API rejected an earlier end with exit 77 and “The block times are locked until the scheduled block ends.” |
| Configuration integrity | After rejected changes, the authoritative configuration exactly matched the test schedule. |
| Editor during block | Reopening showed “Locked until … 4:28 PM”; enable switch, days, time pickers, time zone, sites, and Save were not editable. |
| Automatic release | The post-end check at 4:28:18 p.m. found `Locked: false`, `Enforcing: false`; the test site returned HTTP 200. No cancellation or manual rule removal was used. |
| Editing after release | The editor's tuning controls became editable, and the daemon accepted restoring the original disabled schedule. |
| Cleanup | Original disabled configuration restored; `/etc/hosts` and `/etc/pf.conf` matched pre-test bytes exactly. The test will not recur. |
| Installed copy | Signature verification passed for the Applications copy; its CLI successfully queried the installed service. |

Detailed status snapshots and command results are in `build/live-test/`, including `armed-status.json`, `active-status.json`, `active-results.json`, `after-rejections-status.json`, `expired-status.json`, `unblocked-result.json`, and `final-status.json`.

An initial direct-end diagnostic supplied fractional seconds that the CLI's date parser did not accept. That attempt did not reach the daemon. The table records the subsequent whole-second request, which reached the daemon and received its active-block rejection.

The live test did not reboot the Mac or put it to sleep. The 45 automated schedule checks and package checks also pass; those use a fake blocking engine and temporary storage.
