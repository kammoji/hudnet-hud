#!/usr/bin/env python3
import html
import os
import sys
import tempfile
import time
import urllib.request
import xml.etree.ElementTree as ET

FEED_URL = "https://yle.fi/rss/uutiset/paauutiset"
OUT_FILE = "/tmp/yle_headlines.tsv"
MAX_ITEMS = 3

# Yle's logo is a trademark, so it is NOT bundled in this repo. It is fetched
# from Yle's own site (the icon yle.fi itself serves) into a local cache.
LOGO_URL = "https://yle.fi/ukko/assets/img/yle-logo-180.png"
LOGO_FILE = os.path.expanduser("~/.cache/hudnet-hud/yle-logo.png")
LOGO_MAX_AGE = 30 * 24 * 3600  # refresh monthly
HEADERS = {'User-Agent': 'HudnetHUD/1.0'}


def atomic_write(path, data, mode):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".yle_")
    with os.fdopen(fd, mode, **({'encoding': 'utf-8'} if 'b' not in mode else {})) as f:
        f.write(data)
    os.replace(tmp, path)


def fetch_logo():
    try:
        if os.path.exists(LOGO_FILE) and time.time() - os.path.getmtime(LOGO_FILE) < LOGO_MAX_AGE:
            return
        req = urllib.request.Request(LOGO_URL, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=5) as response:
            data = response.read(512 * 1024)
        if data.startswith(b'\x89PNG\r\n\x1a\n'):  # only ever cache a real PNG
            os.makedirs(os.path.dirname(LOGO_FILE), exist_ok=True)
            atomic_write(LOGO_FILE, data, 'wb')
    except Exception:
        pass  # the HUD simply shows no logo


def clean(text):
    # Collapse whitespace (incl. tabs/newlines) so each item stays on one TSV line
    return " ".join(html.unescape(text or "").split())


def main():
    fetch_logo()
    try:
        req = urllib.request.Request(FEED_URL, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=5) as response:
            xml_data = response.read()

        root = ET.fromstring(xml_data)
        lines = []
        for item in root.findall('.//item')[:MAX_ITEMS]:
            title = clean(item.findtext('title'))
            link = clean(item.findtext('link'))
            if not link.startswith(("https://", "http://")):
                link = ""
            if title:
                # Full headline; wrapping is done by the HUD renderer (scripts/hud.lua)
                lines.append(f"{title}\t{link}")

        # Atomic write so the HUD never reads a half-written file
        atomic_write(OUT_FILE, '\n'.join(lines), 'w')

    except Exception:
        # Fail silently to avoid messing up terminal loops or layout boxes
        sys.exit(0)


if __name__ == "__main__":
    main()
