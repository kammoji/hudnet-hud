#!/bin/bash
killall conky 2>/dev/null || true
REPO_DIR=$(pwd)

# Run an initial manual execution so the news is available instantly upon boot
source "$REPO_DIR/.venv/bin/activate"
python3 "$REPO_DIR/scripts/fetch_yle.py"

# Fire the HUD
conky -c "$REPO_DIR/.conkyrc" &
