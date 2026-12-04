# HUDNET // CORE

An ultra-lightweight, non-sudo system monitor HUD cluster for Linux. Built on Conky and decoupled Python fetchers to bring telemetry, automated workspace trackers, and real-time live data directly to your desktop grid. The only limit is your imagination!

## System Features
* **Zero-Sudo Isolation**: Designed to execute flawlessly within corporate virtual (VDI) or physical desktops without root privileges.
* **Futuristic Typography**: Engineered natively for the angular, chamfered *Chakra Petch* (Google Fonts, SIL OFL 1.1) typeface, bundled in `fonts/`.
* **Active Resource Matrix**: High-density CPU and MEM tracking blocks featuring automated Amber Warning threshold color-swaps at >90% load spike thresholds.
* **Clickable Links**: Full, word-wrapped Yle headlines and the header links open in your default browser (`xdg-open`) on left click and highlight in amber on hover. Rendered by a Lua/Cairo layer (`scripts/hud.lua`), so it needs a Conky build with Lua, Cairo and mouse-event support (`conky -v`).
* **Yle Logo**: The Yle logo is a trademark of Yle and is not included in this repository. `scripts/fetch_yle.py` downloads it from yle.fi into `~/.cache/hudnet-hud/` (refreshed monthly); without it the HUD simply shows no logo. Headlines link directly to their articles on yle.fi, as required by [Yle's RSS terms of use](https://yle.fi/aihe/a/20-10008076).

## Rapid Local Deployment
```bash
git clone https://github.com/kammoji/hudnet-hud.git
cd hudnet-hud
./install.sh
./launch.sh
```
