#!/bin/zsh

set -euo pipefail

app_pid=""
launch_dir=""
launch_executable=""
window_probe_source=""
window_probe_executable=""
log_path=""

cleanup() {
    local exit_code=$?

    if [[ -n "$app_pid" ]] && kill -0 "$app_pid" 2>/dev/null; then
        kill "$app_pid" 2>/dev/null || true
    fi
    if [[ -n "$app_pid" ]]; then
        wait "$app_pid" 2>/dev/null || true
    fi
    if [[ -n "$launch_executable" ]]; then
        rm -f "$launch_executable"
    fi
    if [[ -n "$window_probe_executable" ]]; then
        rm -f "$window_probe_executable"
    fi
    if [[ -n "$window_probe_source" ]]; then
        rm -f "$window_probe_source"
    fi
    if [[ -n "$launch_dir" ]]; then
        rmdir "$launch_dir" 2>/dev/null || true
    fi
    if [[ -n "$log_path" ]]; then
        if (( exit_code == 0 )); then
            rm -f "$log_path"
        else
            print -u2 "Log: $log_path"
        fi
    fi

    return "$exit_code"
}
trap cleanup EXIT

script_dir="${0:A:h}"
project_root="${script_dir:h}"
cd "$project_root"
log_path="$(mktemp "${TMPDIR:-/tmp}/notion-diy-launch-check.XXXXXX")"

swift build
bin_path="$(swift build --show-bin-path)"
executable="${bin_path}/NotionDIY"
launch_dir="$(mktemp -d "${TMPDIR:-/tmp}/notion-diy-launch-check.XXXXXX")"
launch_executable="${launch_dir}/NotionDIYLaunchCheck-$$"
cp "$executable" "$launch_executable"
window_probe_source="${launch_dir}/WindowProbe.swift"
window_probe_executable="${launch_dir}/WindowProbe"
cat >"$window_probe_source" <<'SWIFT'
import AppKit
import CoreGraphics
import Darwin
import Foundation

guard CommandLine.arguments.count == 2,
      let targetPID = Int32(CommandLine.arguments[1])
else {
    exit(2)
}

let windows = CGWindowListCopyWindowInfo(
    [.optionOnScreenOnly, .excludeDesktopElements],
    kCGNullWindowID
) as? [[String: Any]] ?? []
let isVisible = windows.contains { window in
    let ownerPID = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
    let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue
    let alpha = (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 0
    guard let bounds = window[kCGWindowBounds as String] as? [String: NSNumber] else {
        return false
    }
    return ownerPID == targetPID
        && layer == 0
        && alpha > 0
        && (bounds["Width"]?.doubleValue ?? 0) > 1
        && (bounds["Height"]?.doubleValue ?? 0) > 1
}
let isFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID
print(isVisible && isFrontmost ? "ready" : "not-ready")
SWIFT
swiftc "$window_probe_source" -o "$window_probe_executable"

"$launch_executable" >"$log_path" 2>&1 &
app_pid=$!

for _ in {1..50}; do
    if ! kill -0 "$app_pid" 2>/dev/null; then
        print -u2 "FAIL: NotionDIY exited before showing a window."
        exit 1
    fi

    accessibility_result="$(
        osascript - "$app_pid" 2>&1 <<'APPLESCRIPT'
on booleanAttribute(theWindow, attributeName)
    tell application "System Events"
        try
            set attributeValue to value of attribute attributeName of theWindow
            if attributeValue is true then return 1
            if attributeValue is false then return 0
        on error
            return -1
        end try
    end tell
    return -1
end booleanAttribute

on run argv
    set targetPID to item 1 of argv as integer
    tell application "System Events"
        set matchingProcesses to every process whose unix id is targetPID
        if (count of matchingProcesses) is 0 then return "not-ready"

        set targetProcess to item 1 of matchingProcesses
        if (visible of targetProcess is false) or (frontmost of targetProcess is false) then return "not-ready"

        repeat with candidateWindow in windows of targetProcess
            set minimizedValue to my booleanAttribute(candidateWindow, "AXMinimized")
            set mainValue to my booleanAttribute(candidateWindow, "AXMain")
            set focusedValue to my booleanAttribute(candidateWindow, "AXFocused")
            if minimizedValue is 0 and (mainValue is 1 or focusedValue is 1) then
                return "ready"
            end if
        end repeat
    end tell
    return "not-ready"
end run
APPLESCRIPT
    )" && readiness="$accessibility_result" || {
        if [[ "$accessibility_result" == *"-25211"* ]]; then
            readiness="$("$window_probe_executable" "$app_pid")" || readiness="not-ready"
        else
            readiness="not-ready"
        fi
    }

    if [[ "$readiness" == "ready" ]]; then
        print "PASS: NotionDIY is visible and frontmost."
        exit 0
    fi

    sleep 0.1
done

print -u2 "FAIL: NotionDIY stayed hidden or never became frontmost."
exit 1
