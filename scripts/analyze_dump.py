import json
import os
from collections import Counter
from bs4 import BeautifulSoup
import warnings
from bs4 import XMLParsedAsHTMLWarning

# 忽略混合文档下可能残存的警告
warnings.filterwarnings("ignore", category=XMLParsedAsHTMLWarning)

def analyze_html_dump(json_path):
    if not os.path.exists(json_path):
        print(f"❌ Error: Could not find {json_path}")
        return

    with open(json_path, 'r', encoding='utf-8') as f:
        data = json.load(f)
    
    tag_counter = Counter()
    class_counter = Counter()
    dict_class_map = {} 

    print(f"📊 Loaded {len(data)} records. Analyzing as strict XML...")

    for item in data:
        dict_name = item['dictionary']
        raw_xml = item['rawHTML']
        
        if dict_name not in dict_class_map:
            dict_class_map[dict_name] = Counter()

        # 改为 features="xml"，强制以严格 XML 模式解析
        soup = BeautifulSoup(raw_xml, features="xml")
        
        for tag in soup.find_all(True):
            # 记录 Tag 名称，这时候我们应该能看到类似 d:entry, d:dict 这种高价值的苹果特有结构
            tag_counter[tag.name] += 1
            
            # XML 里的 class 可能用各种奇怪的方式绑定，我们依旧捕捉
            classes = tag.get('class', [])
            
            # bs4 的 xml 模式下，class 可能返回字符串而不是列表，做个兼容
            if isinstance(classes, str):
                classes = classes.split()

            for cls in classes:
                class_counter[cls] += 1
                dict_class_map[dict_name][cls] += 1

    print("\n--- Top 20 XML/HTML Tags ---")
    for tag, count in tag_counter.most_common(20):
        print(f"<{tag}>: {count}")

    print("\n--- Top 30 CSS Classes (Semantic Markers) ---")
    for cls, count in class_counter.most_common(30):
        print(f".{cls}: {count}")

    print("\n--- Semantic Classes by Dictionary ---")
    for dict_name, counter in dict_class_map.items():
        if len(counter) > 0:
            print(f"\n[{dict_name}] top 5 classes:")
            for cls, count in counter.most_common(5):
                print(f"  .{cls}: {count}")

if __name__ == "__main__":
    script_dir = os.path.dirname(os.path.abspath(__file__))
    data_file = os.path.join(script_dir, '..', 'data', 'dict_dump.json')
    data_file = os.path.abspath(data_file)
    
    analyze_html_dump(data_file)