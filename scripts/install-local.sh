#!/bin/bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'Run this installer with administrator authorization.' >&2; exit 1; }
app=${1:?Pass the path to the built SelfControl.app}
service=org.selfcontrolapp.schedule.selfcontrold
support='/Library/Application Support/SelfControl Schedule'
helper="/Library/PrivilegedHelperTools/$service"
job="/Library/LaunchDaemons/$service.plist"
source_helper="$app/Contents/Library/LaunchServices/org.eyebeam.selfcontrold"

if [[ -f "$support/schedule.plist" ]] && [[ $(/usr/bin/plutil -extract Configuration.Enabled raw -o - "$support/schedule.plist" 2>/dev/null || true) == true ]]; then
  echo 'The recurring schedule is enabled. Turn it off in the app outside blocked hours before replacing the service.' >&2
  exit 1
fi
if /usr/bin/grep -q '^# BEGIN SELFCONTROL BLOCK' /etc/hosts; then
  echo 'An upstream SelfControl block is active. Let it finish before installing this version.' >&2
  exit 1
fi
[[ -f "$source_helper" && ! -L "$source_helper" ]] || { echo 'The app does not contain the background service.' >&2; exit 1; }
/usr/bin/codesign --verify --deep --strict "$app"
/usr/bin/codesign --verify --strict "$source_helper"
app_requirement=$(/usr/bin/codesign -dr - "$app" 2>&1 | /usr/bin/sed -n 's/^[# ]*designated => //p')
cli_requirement=$(/usr/bin/codesign -dr - "$app/Contents/MacOS/selfcontrol-cli" 2>&1 | /usr/bin/sed -n 's/^[# ]*designated => //p')
[[ -n "$app_requirement" && -n "$cli_requirement" ]] || { echo 'Could not verify client signatures.' >&2; exit 1; }

for directory in "$support" /Library/PrivilegedHelperTools; do
  [[ ! -L "$directory" ]] || { echo "Refusing a symbolic link at $directory" >&2; exit 1; }
  /usr/bin/install -d -o root -g wheel -m 0755 "$directory"
done
policy_tmp=$(/usr/bin/mktemp /private/tmp/selfcontrol-clients.XXXXXX)
job_tmp=$(/usr/bin/mktemp /private/tmp/selfcontrol-job.XXXXXX)
trap 'rm -f "$policy_tmp" "$job_tmp"' EXIT
/usr/bin/plutil -create xml1 "$policy_tmp"
/usr/bin/plutil -insert AppRequirement -string "$app_requirement" "$policy_tmp"
/usr/bin/plutil -insert CLIRequirement -string "$cli_requirement" "$policy_tmp"
/usr/bin/plutil -create xml1 "$job_tmp"
/usr/bin/plutil -insert Label -string "$service" "$job_tmp"
/usr/bin/plutil -insert ProgramArguments -json "[\"$helper\"]" "$job_tmp"
/usr/bin/plutil -insert MachServices -json "{\"$service\":true}" "$job_tmp"
/usr/bin/plutil -insert RunAtLoad -bool YES "$job_tmp"
/usr/bin/plutil -insert KeepAlive -bool YES "$job_tmp"
/usr/bin/plutil -insert ProcessType -string Background "$job_tmp"

/bin/launchctl bootout "system/$service" 2>/dev/null || true
/usr/bin/install -o root -g wheel -m 0755 "$source_helper" "$helper"
/usr/bin/install -o root -g wheel -m 0644 "$policy_tmp" "$support/clients.plist"
/usr/bin/install -o root -g wheel -m 0644 "$job_tmp" "$job"
/bin/launchctl bootstrap system "$job"
echo 'Background service installed. No websites are blocked until you enable and save a schedule.'
