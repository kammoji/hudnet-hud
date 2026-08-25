#!/bin/bash
set -e
echo "=== HUDNET: STARTING LOCAL INSTALLATION ==="
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# 1. Dynamically find the absolute path of the repository root
REPO_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
FONT_SOURCE="$REPO_DIR/fonts/Orbitron-Regular.ttf"

# 2. Ensure the local font directory exists
mkdir -p ~/.local/share/fonts/

# 3. Check, copy, and safely register the bundled Orbitron font
if [ -f "$FONT_SOURCE" ]; then
    cp "$FONT_SOURCE" ~/.local/share/fonts/
    
    # Safe check for fc-cache to prevent crashing on headless systems
    if command -v fc-cache &> /dev/null; then
        fc-cache -f -v ~/.local/share/fonts/
    else
        echo "⚠️ fc-cache not found. Font copied, but cache reload skipped."
    fi
else
    echo "⚠️ Warning: Orbitron-Regular.ttf not found at $FONT_SOURCE. Skipping font installation."
fi

# 4. Generate the localized conky configuration
sed "s|~/scripts|$REPO_DIR/scripts|g" .conkyrc_template > .conkyrc
echo "=== HUDNET SYSTEM ONLINE ==="
