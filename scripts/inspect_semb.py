from bs4 import BeautifulSoup, XMLParsedAsHTMLWarning
import warnings
warnings.filterwarnings('ignore', category=XMLParsedAsHTMLWarning)

html = open('data/html_samples/chrome__牛津英汉汉英词典.html').read()
soup = BeautifulSoup(html, 'lxml')

for i, semb in enumerate(soup.select('.semb')):
    print(f'=== .semb[{i}] ===')
    for child in semb.children:
        if hasattr(child, 'name') and child.name:
            classes = ' '.join(child.get('class', []))
            text = child.get_text()[:60]
            print(f'  <{child.name} class="{classes}"> {repr(text)}')