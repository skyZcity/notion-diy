#!/bin/zsh

set -euo pipefail

script_dir="${0:A:h}"
project_root="${script_dir:h}"
cd "$project_root"

configuration="debug"
output_dir="${project_root}/dist"
skip_codesign=0

usage() {
    cat <<'EOF'
Usage: Scripts/package-app.sh [--release|--debug] [--output DIR] [--skip-codesign]

Builds NotionDIY via SwiftPM and assembles a launchable macOS .app bundle
under dist/NotionDIY.app (override with --output).

Does not notarize or Developer ID sign. Uses ad-hoc codesign by default so
local Gatekeeper is less likely to block Finder launches.
EOF
}

while (( $# > 0 )); do
    case "$1" in
        --release)
            configuration="release"
            shift
            ;;
        --debug)
            configuration="debug"
            shift
            ;;
        --output)
            output_dir="${2:?--output requires a directory}"
            shift 2
            ;;
        --skip-codesign)
            skip_codesign=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            print -u2 "Unknown option: $1"
            usage
            exit 2
            ;;
    esac
done

print "Building NotionDIY ($configuration)…"
swift build -c "$configuration"

bin_path="$(swift build -c "$configuration" --show-bin-path)"
executable="${bin_path}/NotionDIY"
resource_bundle="${bin_path}/NotionDIY_NotionDIY.bundle"
plist_template="${project_root}/Support/AppBundle/Info.plist"
icon_icns="${project_root}/Support/AppBundle/AppIcon.icns"

if [[ ! -x "$executable" ]]; then
    print -u2 "FAIL: missing executable at $executable"
    exit 1
fi
if [[ ! -d "$resource_bundle" ]]; then
    print -u2 "FAIL: missing resource bundle at $resource_bundle"
    exit 1
fi
if [[ ! -f "$plist_template" ]]; then
    print -u2 "FAIL: missing Info.plist template at $plist_template"
    exit 1
fi
if [[ ! -f "$icon_icns" ]]; then
    print -u2 "FAIL: missing app icon at $icon_icns"
    exit 1
fi

app_path="${output_dir}/NotionDIY.app"
contents="${app_path}/Contents"
macos_dir="${contents}/MacOS"
resources_dir="${contents}/Resources"

rm -rf "$app_path"
mkdir -p "$macos_dir" "$resources_dir"

cp "$executable" "${macos_dir}/NotionDIY"
chmod +x "${macos_dir}/NotionDIY"
cp -R "$resource_bundle" "${resources_dir}/NotionDIY_NotionDIY.bundle"
cp "$plist_template" "${contents}/Info.plist"
cp "$icon_icns" "${resources_dir}/AppIcon.icns"

# SPM Bundle.module also probes next to the executable for bare launches.
# Keep a sibling copy so both .app and unpackaged layouts resolve resources.
cp -R "$resource_bundle" "${macos_dir}/NotionDIY_NotionDIY.bundle"

if (( skip_codesign == 0 )); then
    if command -v codesign >/dev/null 2>&1; then
        codesign --force --deep -s - "$app_path" >/dev/null
    else
        print -u2 "WARN: codesign not found; skipping ad-hoc signature"
    fi
fi

print "PASS: assembled $app_path"
print "Open with: open \"$app_path\""
