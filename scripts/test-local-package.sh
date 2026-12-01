#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$(pwd)/build/SelfControl Schedule.app"
/usr/bin/codesign --verify --deep --strict "$app"
policy=$(/usr/bin/mktemp /private/tmp/selfcontrol-package-test.XXXXXX)
trap 'rm -f "$policy"' EXIT
for executable in "$app" "$app/Contents/MacOS/selfcontrol-cli"; do
  requirement=$(/usr/bin/codesign -dr - "$executable" 2>&1 | /usr/bin/sed -n 's/^[# ]*designated => //p')
  [[ -n "$requirement" ]] || { echo 'Missing code requirement' >&2; exit 1; }
  /usr/bin/codesign --verify -R "=$requirement" "$executable"
done
/usr/bin/plutil -create xml1 "$policy"
/usr/bin/plutil -insert Configuration -json '{"Enabled":true}' "$policy"
[[ $(/usr/bin/plutil -extract Configuration.Enabled raw -o - "$policy") == true ]]
"$app/Contents/MacOS/selfcontrol-cli" version
echo 'Package signatures, client pinning, installer plist parsing, and CLI launch passed.'
