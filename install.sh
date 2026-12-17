#!/bin/bash
# Installs Motion Nudge for the current user and allows unsigned panels.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/Library/Application Support/Adobe/CEP/extensions/MotionNudge"
mkdir -p "$DEST"
cp -R "$DIR/CSXS" "$DIR/host" "$DIR/js" "$DIR/index.html" "$DEST/"
for v in 9 10 11 12 13; do defaults write com.adobe.CSXS.$v PlayerDebugMode 1; done
echo "Installed to: $DEST"
echo "Restart Premiere Pro, then open Window > Extensions > Motion Nudge."
