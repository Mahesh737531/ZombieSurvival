#!/usr/bin/env bash
# Latest successful build ni phone Downloads lo ki teestundi.
set -euo pipefail

REPO="${REPO:-Mahesh737531/ZombieSurvival}"
WORKFLOW="${WORKFLOW:-Godot Android Build}"
ARTIFACT="${ARTIFACT:-ZombieSurvival-APK}"
DEST="${DEST:-/storage/emulated/0/Download/ZombieSurvival.apk}"
TMPROOT="${TMPDIR:-/data/data/com.termux/files/usr/tmp}"

command -v gh >/dev/null || { echo "gh CLI ledu" >&2; exit 1; }
command -v unzip >/dev/null || { echo "unzip ledu" >&2; exit 1; }

RUN_ID="$(gh run list --repo "$REPO" --workflow "$WORKFLOW" --status success \
  --limit 1 --json databaseId --jq '.[0].databaseId')"
[ -n "$RUN_ID" ] || { echo "Success aina build ledu" >&2; exit 1; }

TMP="$(mktemp -d "$TMPROOT/zs-apk.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "Run: $RUN_ID"
gh run download "$RUN_ID" --repo "$REPO" --name "$ARTIFACT" --dir "$TMP"

APK="$(find "$TMP" -type f -name 'ZombieSurvival.apk' | head -n 1)"
[ -n "$APK" ] || { echo "APK artifact lo ledu" >&2; exit 1; }

mkdir -p "$(dirname "$DEST")"
cp "$APK" "$DEST"
echo "Ready: $DEST ($(du -h "$DEST" | cut -f1))"
