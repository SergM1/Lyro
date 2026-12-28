#!/bin/bash
set -euo pipefail

# Lyro Release Script
# Usage: ./scripts/release.sh [version]
# Example: ./scripts/release.sh 1.1.0
#
# What it does:
# 1. Builds a Release .app bundle
# 2. Zips it
# 3. Creates a GitHub Release with the zip attached

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$PROJECT_DIR/Lyro.xcodeproj"
SCHEME="Lyro"
BUILD_DIR="$PROJECT_DIR/build"
DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"

# --- Version ---

VERSION="${1:-}"
if [ -z "$VERSION" ]; then
    # Read current version from project
    VERSION=$(grep -m1 'MARKETING_VERSION' "$PROJECT/project.pbxproj" | sed 's/.*= *//;s/;.*//' | tr -d ' ')
    echo "No version specified, using current: $VERSION"
fi

TAG="v$VERSION"

# --- Preflight checks ---

echo ""
echo "=== Lyro Release $TAG ==="
echo ""

# Check for uncommitted changes
if ! git -C "$PROJECT_DIR" diff --quiet HEAD 2>/dev/null; then
    echo "ERROR: You have uncommitted changes. Commit or stash them first."
    exit 1
fi

# Check if tag already exists
if git -C "$PROJECT_DIR" rev-parse "$TAG" >/dev/null 2>&1; then
    echo "ERROR: Tag $TAG already exists. Bump the version or delete the old tag."
    exit 1
fi

# Check gh is authenticated
if ! gh auth status >/dev/null 2>&1; then
    echo "ERROR: gh is not authenticated. Run: gh auth login"
    exit 1
fi

# --- Build ---

echo "[1/4] Building Release..."
rm -rf "$BUILD_DIR"

DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild \
    -scheme "$SCHEME" \
    -project "$PROJECT" \
    -configuration Release \
    -derivedDataPath "$BUILD_DIR/DerivedData" \
    ENABLE_DEBUG_DYLIB=NO \
    clean build 2>&1 | tail -5

APP_PATH=$(find "$BUILD_DIR/DerivedData" -name "Lyro.app" -type d | head -1)

if [ -z "$APP_PATH" ]; then
    echo "ERROR: Lyro.app not found in build output."
    exit 1
fi

echo "   Built: $APP_PATH"

# --- Package ---

echo "[2/4] Packaging zip..."
ZIP_NAME="Lyro-$VERSION-macOS.zip"
ZIP_PATH="$BUILD_DIR/$ZIP_NAME"

# Create zip with just the .app (no nested folders)
cd "$(dirname "$APP_PATH")"
ditto -c -k --keepParent "Lyro.app" "$ZIP_PATH"
cd "$PROJECT_DIR"

ZIP_SIZE=$(du -h "$ZIP_PATH" | cut -f1)
echo "   Created: $ZIP_NAME ($ZIP_SIZE)"

# --- Create GitHub Release ---

echo "[3/4] Creating GitHub Release $TAG..."

gh release create "$TAG" "$ZIP_PATH" \
    --repo "SergM1/Lyro" \
    --title "Lyro $VERSION" \
    --notes "$(cat <<EOF
## Lyro $VERSION

### Installation
1. Download **$ZIP_NAME** below
2. Unzip and drag **Lyro.app** to your Applications folder
3. Open it. The first time, macOS blocks it: go to System Settings → Privacy & Security and click Open Anyway
4. The welcome window explains the permissions and shows how Lyro works

### Requirements
- macOS 14.0 (Sonoma) or later
- Spotify desktop app or Apple Music
EOF
)"

echo "[4/4] Cleaning up build artifacts..."
rm -rf "$BUILD_DIR"

echo ""
echo "=== Done! ==="
RELEASE_URL="https://github.com/SergM1/Lyro/releases/tag/$TAG"
echo "Release: $RELEASE_URL"
echo ""
