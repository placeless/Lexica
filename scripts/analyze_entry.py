import sys
import os
from bs4 import BeautifulSoup, XMLParsedAsHTMLWarning
import warnings
warnings.filterwarnings('ignore', category=XMLParsedAsHTMLWarning)

if len(sys.argv) < 2:
    print("Usage: uv run scripts/inspect_html.py <file.html>")
    print("       uv run scripts/inspect_html.py chrome__牛津英汉汉英词典.html")
    sys.exit(1)

path = sys.argv[1]
if not os.path.exists(path):
    path = os.path.join('data/html_samples', sys.argv[1])

html = open(path).read()
soup = BeautifulSoup(html, 'lxml')

SELECTORS = [
    '.gramb', '.semb', '.ps', '.trg', '.ind', '.trgg',
    '.hasSn', '.gp', '.x_xdh',
    'exp', 'def', 'type', 'sample', 'sl', 'cn',
    '.collins_en_cn', '.st', '.def_cn', '.caption',
    '.bello', '.col-pr', '.rae-table',
]

print(f"📄 File: {path}\n")
for sel in SELECTORS:
    try:
        nodes = soup.select(sel)
    except Exception:
        nodes = soup.find_all(sel)
    if not nodes:
        continue
    print(f"[{sel}] → {len(nodes)} node(s)")
    for n in nodes[:3]:
        text = n.get_text(separator=' ', strip=True)[:100]
        print(f"  {text!r}")
    if len(nodes) > 3:
        print(f"  ... ({len(nodes) - 3} more)")
    print()