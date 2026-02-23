#!/usr/bin/env bash
#
# Bumps version across all project manifests and creates a git tag.
#
# Usage:
#   ./scripts/version-bump.sh <new-version>
#   ./scripts/version-bump.sh 0.2.0
#
# Files updated:
#   - mix.exs
#   - desktop/src-tauri/tauri.conf.json
#   - desktop/package.json
#   - desktop/src-tauri/Cargo.toml

set -euo pipefail

if [ $# -ne 1 ]; then
  echo "Usage: $0 <new-version>"
  echo "Example: $0 0.2.0"
  exit 1
fi

NEW_VERSION="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# Validate semver format
if ! echo "$NEW_VERSION" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9.]+)?$'; then
  echo "Error: Version must be semver (e.g., 1.2.3 or 1.2.3-rc.1)"
  exit 1
fi

echo "Bumping version to $NEW_VERSION across all manifests..."

# 1. mix.exs
sed -i.bak -E "s/version: \"[^\"]+\"/version: \"$NEW_VERSION\"/" "$ROOT/mix.exs"
rm -f "$ROOT/mix.exs.bak"
echo "  Updated mix.exs"

# 2. tauri.conf.json
sed -i.bak -E "s/\"version\": \"[^\"]+\"/\"version\": \"$NEW_VERSION\"/" "$ROOT/desktop/src-tauri/tauri.conf.json"
rm -f "$ROOT/desktop/src-tauri/tauri.conf.json.bak"
echo "  Updated desktop/src-tauri/tauri.conf.json"

# 3. desktop/package.json
sed -i.bak -E "s/\"version\": \"[^\"]+\"/\"version\": \"$NEW_VERSION\"/" "$ROOT/desktop/package.json"
rm -f "$ROOT/desktop/package.json.bak"
echo "  Updated desktop/package.json"

# 4. Cargo.toml (only the first version line — the package version)
sed -i.bak -E '0,/^version = "[^"]+"/s/^version = "[^"]+"/version = "'"$NEW_VERSION"'"/' "$ROOT/desktop/src-tauri/Cargo.toml"
rm -f "$ROOT/desktop/src-tauri/Cargo.toml.bak"
echo "  Updated desktop/src-tauri/Cargo.toml"

echo ""
echo "Version bumped to $NEW_VERSION in all files."
echo ""
echo "Next steps:"
echo "  git add mix.exs desktop/src-tauri/tauri.conf.json desktop/package.json desktop/src-tauri/Cargo.toml"
echo "  git commit -m \"chore: bump version to $NEW_VERSION\""
echo "  git tag v$NEW_VERSION"
echo "  git push origin main --tags"
