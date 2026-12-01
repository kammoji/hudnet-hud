#!/usr/bin/env python3
import html
import os
import sys
import tempfile
import urllib.request
import xml.etree.ElementTree as ET

FEED_URL = "https://yle.fi/rss/uutiset/paauutiset"
OUT_FILE = "/tmp/yle_headlines.tsv"
MAX_ITEMS = 3


def clean(text):
    # Collapse whitespace (incl. tabs/newlines) so each item stays on one TSV line
    return " ".join(html.unescape(text or "").split())


def main():
    try:
        req = urllib.request.Request(FEED_URL, headers={'User-Agent': 'HudnetHUD/1.0'})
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
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(OUT_FILE), prefix=".yle_")
        with os.fdopen(fd, 'w', encoding='utf-8') as f:
            f.write('\n'.join(lines))
        os.replace(tmp, OUT_FILE)

    except Exception:
        # Fail silently to avoid messing up terminal loops or layout boxes
        sys.exit(0)


if __name__ == "__main__":
    main()
