#!/bin/bash
set -e
echo "=== HUDNET: STARTING LOCAL INSTALLATION ==="
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# 1. Dynamically find the absolute path of the repository root
REPO_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
FONT_DIR="$REPO_DIR/fonts"

# 2. Ensure the local font directory exists
mkdir -p ~/.local/share/fonts/

# 3. Check, copy, and safely register the bundled Chakra Petch fonts
if compgen -G "$FONT_DIR/*.ttf" > /dev/null; then
    cp "$FONT_DIR"/*.ttf ~/.local/share/fonts/

    # Safe check for fc-cache to prevent crashing on headless systems
    if command -v fc-cache &> /dev/null; then
        fc-cache -f -v ~/.local/share/fonts/
    else
        echo "⚠️ fc-cache not found. Font copied, but cache reload skipped."
    fi
else
    echo "⚠️ Warning: no .ttf fonts found in $FONT_DIR. Skipping font installation."
fi

# 4. Generate the localized conky configuration
sed "s|~/scripts|$REPO_DIR/scripts|g" .conkyrc_template > .conkyrc
echo "=== HUDNET SYSTEM ONLINE ==="
