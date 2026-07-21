#!/bin/zsh

set -euo pipefail

script_dir="${0:A:h}"
project_root="${script_dir:h}"
cd "$project_root"

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/notion-diy-app-bundle-check.XXXXXX")"
cleanup() {
    rm -rf "$tmp_root"
}
trap cleanup EXIT

"$script_dir/package-app.sh" --debug --output "$tmp_root" --skip-codesign

app_path="${tmp_root}/NotionDIY.app"
contents="${app_path}/Contents"

fail() {
    print -u2 "FAIL: $1"
    exit 1
}

[[ -d "$app_path" ]] || fail "app bundle missing"
[[ -f "${contents}/Info.plist" ]] || fail "Info.plist missing"
[[ -x "${contents}/MacOS/NotionDIY" ]] || fail "executable missing or not executable"
[[ -d "${contents}/Resources/NotionDIY_NotionDIY.bundle" ]] || fail "Resources resource bundle missing"
[[ -d "${contents}/MacOS/NotionDIY_NotionDIY.bundle" ]] || fail "MacOS sibling resource bundle missing"
[[ -f "${contents}/Resources/NotionDIY_NotionDIY.bundle/Contents/Resources/DesignRenderer/index.html" ]] \
    || fail "DesignRenderer index.html missing from resource bundle"

bundle_id="$(
    /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${contents}/Info.plist" 2>/dev/null || true
)"
[[ "$bundle_id" == "city.skyz.NotionDIY" ]] || fail "unexpected CFBundleIdentifier: ${bundle_id:-<empty>}"

executable_name="$(
    /usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "${contents}/Info.plist" 2>/dev/null || true
)"
[[ "$executable_name" == "NotionDIY" ]] || fail "unexpected CFBundleExecutable: ${executable_name:-<empty>}"

print "PASS: NotionDIY.app layout and Info.plist look valid."
