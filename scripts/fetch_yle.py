#!/usr/bin/env python3
import urllib.request
import xml.etree.ElementTree as ET
import html
import sys

def main():
    try:
        # Fetch Yle's main public RSS feed
        url = "https://yle.fi/rss/uutiset/paauutiset"
        req = urllib.request.Request(url, headers={'User-Agent': 'HudnetHUD/1.0'})
        
        with urllib.request.urlopen(req, timeout=5) as response:
            xml_data = response.read()
        
        # Parse XML structure
        root = ET.fromstring(xml_data)
        items = root.findall('.//item')
        
        output_lines = []
        # Extract top 3 crisp headlines for high data-density
        for item in items[:3]:
            title = item.find('title').text
            clean_title = html.unescape(title).strip()
            
            # Squeeze and truncate to keep it within your 240px wide footprint
            if len(clean_title) > 34:
                clean_title = clean_title[:31] + "..."
                
            output_lines.append(f"> {clean_title}")
        
        # Write cleanly to a fast local temporary data sink
        with open('/tmp/yle_headlines.txt', 'w') as f:
            f.write('\n'.join(output_lines))

    except Exception:
        # Fail silently to avoid messing up terminal loops or layout boxes
        sys.exit(0)

if __name__ == "__main__":
    main()
