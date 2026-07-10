#!/bin/zsh

set -euo pipefail

app_pid=""
launch_dir=""
launch_executable=""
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

"$launch_executable" >"$log_path" 2>&1 &
app_pid=$!

for _ in {1..50}; do
    if ! kill -0 "$app_pid" 2>/dev/null; then
        print -u2 "FAIL: NotionDIY exited before showing a window."
        exit 1
    fi

    readiness="$(
        osascript - "$app_pid" <<'APPLESCRIPT'
on run argv
    set targetPID to item 1 of argv as integer
    tell application "System Events"
        set matchingProcesses to every process whose unix id is targetPID
        if (count of matchingProcesses) is 0 then return "not-ready"

        set targetProcess to item 1 of matchingProcesses
        set windowCount to count of windows of targetProcess
        if (visible of targetProcess is true) and (frontmost of targetProcess is true) and (windowCount > 0) then
            return "ready"
        end if
    end tell
    return "not-ready"
end run
APPLESCRIPT
    )" || readiness="not-ready"

    if [[ "$readiness" == "ready" ]]; then
        print "PASS: NotionDIY is visible and frontmost."
        exit 0
    fi

    sleep 0.1
done

print -u2 "FAIL: NotionDIY stayed hidden or never became frontmost."
exit 1
