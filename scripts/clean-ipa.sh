#!/usr/bin/env bash
# Prepare an .ipa for Sideloadly: list what it holds, replace symlinks with
# real files, drop stale _CodeSignature folders and sign every piece ad hoc
# again from the inside out, so no sealed file differs from its seal.
#   scripts/clean-ipa.sh path/to/app.ipa
set -euo pipefail
ipa="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
unzip -q "$ipa"
app="$(find Payload -maxdepth 1 -name '*.app' | head -1)"
echo "== nested bundles"; find "$app" -mindepth 1 \( -name '*.framework' -o -name '*.appex' -o -name '*.bundle' -o -name '*.app' \) -print
echo "== symlinks"; find "$app" -type l -print -exec readlink {} \;
echo "== signature folders"; find "$app" -name _CodeSignature -print
echo "== top level"; ls -la "$app"
# Replace each symlink with a copy of what it points to.
find "$app" -type l | while read -r link; do
  cp -RL "$link" "$link.real" && rm "$link" && mv "$link.real" "$link"
done
find "$app" \( -name '.DS_Store' -o -name '._*' \) -delete
find "$app" -name _CodeSignature -prune -exec rm -rf {} +
# Fresh ad-hoc signatures, inside out: loose Mach-O files, nested bundles, the app.
find "$app" -type f | while read -r file; do
  if file -b "$file" | grep -q 'Mach-O'; then codesign --force --sign - "$file"; fi
done
find "$app" -mindepth 1 -depth -type d \( -name '*.framework' -o -name '*.appex' -o -name '*.bundle' -o -name '*.app' \) \
  -exec sh -c 'codesign --force --sign - "$1" || echo "not signed: $1"' _ {} \;
codesign --force --sign - "$app"
codesign --verify --deep --strict --verbose=2 "$app" || echo "verify reported a problem (see above)"
rm -f "$ipa"
COPYFILE_DISABLE=1 /usr/bin/zip -qr "$ipa" Payload
echo "Cleaned $ipa"
