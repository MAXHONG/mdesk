#!/bin/bash
# Only the isolated Mac release job imports credentials. Never run the downloaded app here.
set +x
set -euo pipefail
umask 077
: "${RUNNER_TEMP:?}" "${CERT_P12:?}" "${CERT_PASSWORD:?}" "${NOTARY_P8:?}" "${NOTARY_KEY_ID:?}" "${NOTARY_ISSUER:?}"

assets="$PWD/staging/assets"
(cd "$assets" && shasum -a 256 -c SHA256SUMS)
tmp=$(mktemp -d "$RUNNER_TEMP/mdesk.XXXXXXXX")
keychain="$tmp/mdesk.keychain-db"
original=()
while IFS= read -r path; do
  original+=("$path")
done < <(security list-keychains -d user | sed -E 's/^[[:space:]]*"//;s/"$//')
cleanup() {
  if [[ -e "$keychain" ]]; then
    security delete-keychain "$keychain" || true
    security list-keychains -d user -s "${original[@]}" || true
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

printf '%s' "$CERT_P12" | base64 -D > "$tmp/identity.p12"
api_key="$tmp/AuthKey_${NOTARY_KEY_ID}.p8"
printf '%s' "$NOTARY_P8" | base64 -D > "$api_key"
unset CERT_P12 NOTARY_P8
xcrun notarytool --version
auth=(--key "$api_key" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
xcrun notarytool history "${auth[@]}" --output-format json >/dev/null
password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 7800 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$tmp/identity.p12" -k "$keychain" -P "$CERT_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
unset CERT_PASSWORD
rm "$tmp/identity.p12"
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
unset password
security list-keychains -d user -s "$keychain" "${original[@]}"
identity=$(security find-identity -v -p codesigning "$keychain" | awk '/"Developer ID Application: / {print $2}')
[[ "$identity" =~ ^[0-9A-Fa-f]{40}$ ]] || { echo 'Expected one valid Developer ID Application identity'; exit 1; }

for arch in arm64 x64; do
  echo "Signing MDesk for $arch"
  cpu=arm64
  if [[ "$arch" == x64 ]]; then cpu=x86_64; fi
  name="mdesk-macos-$arch.zip"
  dir="$tmp/$arch"
  app="$dir/MDesk.app"
  ditto -xk "$assets/$name" "$dir"
  test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = com.8aai.mdesk
  test "$(plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")" = MDesk
  lipo "$app/Contents/MacOS/MDesk" -verify_arch "$cpu"
  lipo "$app/Contents/MacOS/service" -verify_arch "$cpu"
  codesign --verify --strict --deep "$app"
  bash .github/scripts/sign-macos-app.sh "$app" "$identity" flutter/macos/Runner/Release.entitlements

  ditto -c -k --sequesterRsrc --keepParent "$app" "$tmp/$name"
  echo "Submitting $name to Apple"
  xcrun notarytool submit "$tmp/$name" "${auth[@]}" --no-s3-acceleration \
    --wait --timeout 45m --output-format json > "$dir/result.json"
  status=$(plutil -extract status raw "$dir/result.json")
  if [[ "$status" != Accepted ]]; then
    echo "::error::Apple returned $status for $arch. Check the team's notarization history."
    exit 1
  fi
  for delay in 0 10 30; do
    sleep "$delay"
    if xcrun stapler staple "$app"; then break; fi
  done
  xcrun stapler validate "$app"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$dir/$name"
  ditto -xk "$dir/$name" "$dir/check"
  final="$dir/check/MDesk.app"
  codesign --verify --strict --deep -R='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and identifier "com.8aai.mdesk"' "$final"
  xcrun stapler validate "$final"
  spctl --assess --type execute "$final"
  mv "$dir/$name" "$assets/$name"
  echo "MDesk $arch passed Developer ID, Apple notarization, stapling and Gatekeeper checks." >> "$GITHUB_STEP_SUMMARY"
done
(cd "$assets" && shasum -a 256 LICENCE mdesk-* > SHA256SUMS)
