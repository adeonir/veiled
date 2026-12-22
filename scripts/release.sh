#!/bin/bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "$0")/.." && pwd -P)

if [[ -f "$repo/.env.release" ]]; then
    while IFS='=' read -r key value || [[ -n "$key" ]]; do
        if [[ "$key" == VEILED_SIGNING_IDENTITY && -z "${VEILED_SIGNING_IDENTITY:-}" ]]; then
            VEILED_SIGNING_IDENTITY=$value
        fi
    done < "$repo/.env.release"
fi

identity=${VEILED_SIGNING_IDENTITY:-}
notary_profile=${VEILED_NOTARY_PROFILE:-notary}
sparkle_account=${VEILED_SPARKLE_ACCOUNT:-veiled}
sparkle_bin=${SPARKLE_BIN_DIR:-}
skip_notarization=false

case "${1:-}" in
    --skip-notarization) skip_notarization=true ;;
    "") ;;
    *) echo "Usage: $0 [--skip-notarization]" >&2; exit 2 ;;
esac

if [[ -z "$identity" ]]; then
    echo "Set VEILED_SIGNING_IDENTITY to the full Developer ID Application identity, in the shell or in .env.release." >&2
    exit 2
fi
check_sparkle_bin() {
    if [[ ! -x "$sparkle_bin/generate_keys" || ! -x "$sparkle_bin/sign_update" || ! -x "$sparkle_bin/generate_appcast" ]]; then
        echo "Sparkle's generate_keys, sign_update, and generate_appcast must be executable in $sparkle_bin." >&2
        exit 2
    fi
}
if [[ -n "$sparkle_bin" ]]; then
    check_sparkle_bin
fi

mkdir -p "$repo/.build"
work_dir=$(mktemp -d "$repo/.build/distribution.XXXXXX")
archive_path="$work_dir/Veiled.xcarchive"
app="$archive_path/Products/Applications/Veiled.app"
submission="$work_dir/Veiled-notarization.zip"
feed_dir="$work_dir/feed"
update_archive="$work_dir/Veiled.zip"
appcast_file="$feed_dir/appcast.xml"
signature_file="$work_dir/Veiled.edSignature"
public_key_file="$work_dir/SUPublicEDKey"

xcodebuild \
    -project "$repo/App/Veiled.xcodeproj" \
    -scheme VeiledApp \
    -configuration Release \
    -derivedDataPath "$work_dir/DerivedData" \
    -archivePath "$archive_path" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    archive

if [[ -z "$sparkle_bin" ]]; then
    sparkle_bin="$work_dir/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin"
    check_sparkle_bin
fi

sparkle_source="$work_dir/DerivedData/SourcePackages/checkouts/Sparkle"
if [[ ! -d "$sparkle_source" ]]; then
    echo "Missing Sparkle source checkout: $sparkle_source" >&2
    exit 1
fi
xcodebuild \
    -project "$sparkle_source/Sparkle.xcodeproj" \
    -scheme sparkle-cli \
    -configuration Release \
    -derivedDataPath "$work_dir/SparkleTool" \
    PRODUCT_BUNDLE_IDENTIFIER=com.veiled.sparkle-cli \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    build
sparkle_cli="$work_dir/SparkleTool/Build/Products/Release/sparkle.app/Contents/MacOS/sparkle"
if [[ ! -f "$sparkle_cli" ]]; then
    echo "Missing Sparkle updater: $sparkle_cli" >&2
    exit 1
fi
cp "$sparkle_cli" "$app/Contents/MacOS/sparkle"
chmod +x "$app/Contents/MacOS/sparkle"

for executable in "$app/Contents/MacOS/veiled-cli" "$app/Contents/MacOS/VeiledAgent" "$app/Contents/MacOS/sparkle"; do
    if [[ ! -f "$executable" ]]; then
        echo "Missing nested executable: $executable" >&2
        exit 1
    fi
    codesign --force --options runtime --timestamp --sign "$identity" "$executable"
done
sparkle="$app/Contents/Frameworks/Sparkle.framework"
if [[ -d "$sparkle" ]]; then
    for nested in "$sparkle"/Versions/B/XPCServices/*.xpc "$sparkle/Versions/B/Updater.app"; do
        if [[ -e "$nested" ]]; then
            codesign --force --options runtime --timestamp --sign "$identity" "$nested"
        fi
    done
    codesign --force --options runtime --timestamp --sign "$identity" "$sparkle/Versions/B/Autoupdate"
    codesign --force --options runtime --timestamp --sign "$identity" "$sparkle"
fi
codesign --force --options runtime --timestamp --sign "$identity" "$app"

codes_to_verify=("$app/Contents/MacOS/veiled-cli" "$app/Contents/MacOS/VeiledAgent" "$app/Contents/MacOS/sparkle")
if [[ -d "$sparkle" ]]; then
    codes_to_verify+=("$sparkle")
fi
codes_to_verify+=("$app")
for code in "${codes_to_verify[@]}"; do
    codesign --verify --deep --strict --verbose=2 "$code"
    authority=$(codesign -dv --verbose=4 "$code" 2>&1 | sed -n 's/^Authority=//p' | head -1)
    if [[ "$authority" != "$identity" ]]; then
        echo "Unexpected signing authority for $code: $authority" >&2
        exit 1
    fi
done

ditto -c -k --sequesterRsrc --keepParent "$app" "$submission"
if [[ "$skip_notarization" == false ]]; then
    xcrun notarytool submit "$submission" --keychain-profile "$notary_profile" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl -a -vvv -t execute "$app"
fi

ditto -c -k --sequesterRsrc --keepParent "$app" "$update_archive"
"$sparkle_bin/generate_keys" --account "$sparkle_account"
"$sparkle_bin/generate_keys" --account "$sparkle_account" -p > "$public_key_file"
"$sparkle_bin/sign_update" --account "$sparkle_account" "$update_archive" > "$signature_file"
signature=$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$signature_file")
if [[ -z "$signature" ]]; then
    echo "Sparkle did not produce an EdDSA signature." >&2
    exit 1
fi
"$sparkle_bin/sign_update" --account "$sparkle_account" --verify "$update_archive" "$signature"
mkdir -p "$feed_dir"
cp "$update_archive" "$feed_dir/Veiled.zip"
appcast_args=(--account "$sparkle_account")
if [[ -n "${VEILED_DOWNLOAD_URL_PREFIX:-}" ]]; then
    appcast_args+=(--download-url-prefix "$VEILED_DOWNLOAD_URL_PREFIX")
fi
"$sparkle_bin/generate_appcast" "${appcast_args[@]}" "$feed_dir"
if [[ ! -f "$appcast_file" ]] || ! grep -q 'sparkle:edSignature=' "$appcast_file"; then
    echo "Sparkle did not produce a signed appcast." >&2
    exit 1
fi
# Installed apps reject a feed without a valid signature of its own.
"$sparkle_bin/sign_update" --account "$sparkle_account" --verify "$appcast_file"

printf 'Distribution directory: %s\n' "$work_dir"
printf 'Update archive: %s\n' "$update_archive"
printf 'Appcast: %s\n' "$appcast_file"
printf 'EdDSA signature: %s\n' "$signature_file"
printf 'SUPublicEDKey: %s\n' "$(cat "$public_key_file")"
