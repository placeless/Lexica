import os
from bs4 import BeautifulSoup, XMLParsedAsHTMLWarning
import warnings
warnings.filterwarnings('ignore', category=XMLParsedAsHTMLWarning)

html_dir = 'data/html_samples'
for fname in sorted(os.listdir(html_dir)):
    if not fname.endswith('.html'): continue
    word, dict_name = fname.replace('.html','').split('__', 1)
    html = open(os.path.join(html_dir, fname)).read()
    soup = BeautifulSoup(html, 'lxml')
    tags = [(t.name, ' '.join(t.get('class', []))) for t in soup.find_all(True) if t.get('class')]
    unique = list(dict.fromkeys(f'<{n} .{c}>' for n,c in tags))
    print(f'\n=== {word} [{dict_name}] ===')
    for t in unique[:15]:
        print(f'  {t}')