#!/bin/bash
set -e
echo "=== HUDNET: STARTING LOCAL INSTALLATION ==="
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

mkdir -p ~/.local/share/fonts/
if [ -f "Neuropol.otf" ]; then
    cp Neuropol.otf ~/.local/share/fonts/
    fc-cache -f -v ~/.local/share/fonts/
fi

REPO_DIR=$(pwd)
sed "s|~/scripts|$REPO_DIR/scripts|g" .conkyrc_template > .conkyrc
echo "=== HUDNET SYSTEM ONLINE ==="
