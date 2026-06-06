#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import re
import unicodedata
from collections import Counter, defaultdict
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from bs4 import BeautifulSoup, XMLParsedAsHTMLWarning
import warnings

warnings.filterwarnings("ignore", category=XMLParsedAsHTMLWarning)

PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_RULES = PROJECT_ROOT / "config" / "rules.json"
DEFAULT_SAMPLES = PROJECT_ROOT / "data" / "html_samples"
DEFAULT_DUMP = PROJECT_ROOT / "data" / "dict_dump.json"


@dataclass(frozen=True)
class Sample:
    path: Path
    word: str
    dictionary: str


def load_json(path: Path) -> Any:
    with path.open(encoding="utf-8") as handle:
        return json.load(handle)


def soup_for(path: Path) -> BeautifulSoup:
    return BeautifulSoup(path.read_text(encoding="utf-8"), "lxml")


def text_of(node: Any, limit: int = 120) -> str:
    text = " ".join(node.get_text(" ", strip=True).split())
    return text if len(text) <= limit else text[: limit - 1] + "..."


def safe_select(node: Any, selector: str, failures: list[str] | None = None) -> list[Any]:
    if not selector:
        return []
    try:
        return list(node.select(selector))
    except Exception as error:
        message = f"selector failed: {selector!r}: {error}"
        print(f"    ! {message}")
        if failures is not None:
            failures.append(message)
        return []


def sample_from_path(path: Path) -> Sample:
    stem = path.stem
    if "__" not in stem:
        return Sample(path=path, word=unicodedata.normalize("NFC", stem), dictionary="")
    word, dictionary = stem.split("__", 1)
    return Sample(
        path=path,
        word=unicodedata.normalize("NFC", word),
        dictionary=unicodedata.normalize("NFC", dictionary.replace("_", " ")),
    )


def sample_files(samples_dir: Path) -> list[Sample]:
    if not samples_dir.exists():
        return []
    return [sample_from_path(path) for path in sorted(samples_dir.glob("*.html"))]


def sanitize_filename(value: str) -> str:
    value = value.replace("/", "-").replace(":", "-").strip()
    value = re.sub(r"\s+", "_", value)
    return value or "Unknown"


def source_selector(source: str) -> str:
    source = source.strip()
    if source == "self":
        return ""
    if source.startswith("self "):
        return source.removeprefix("self ").strip()
    if source.startswith("document "):
        return source.removeprefix("document ").strip()
    if source.startswith("previousSibling "):
        return source.removeprefix("previousSibling ").strip()
    if source.startswith("closest("):
        close = source.find(")")
        if close >= 0:
            return source[close + 1 :].strip()
    return source


def field_sources(field_rule: Any) -> list[str]:
    if isinstance(field_rule, str):
        return [field_rule]
    if isinstance(field_rule, list):
        return [item for item in field_rule if isinstance(item, str)]
    return []


def print_samples(args: argparse.Namespace) -> None:
    samples = sample_files(args.samples)
    if not samples:
        print(f"No HTML samples found in {args.samples}")
        return

    by_dict: dict[str, list[Sample]] = defaultdict(list)
    for sample in samples:
        by_dict[sample.dictionary].append(sample)

    for dictionary, group in sorted(by_dict.items()):
        print(f"{dictionary or '(unknown dictionary)'}: {len(group)} sample(s)")
        for sample in group:
            print(f"  - {sample.word}: {sample.path.relative_to(PROJECT_ROOT)}")


def print_inventory(args: argparse.Namespace) -> None:
    samples = sample_files(args.samples)
    if not samples:
        print(f"No HTML samples found in {args.samples}")
        return

    for sample in samples:
        soup = soup_for(sample.path)
        tags = Counter(tag.name for tag in soup.find_all(True))
        classes = Counter(
            cls
            for tag in soup.find_all(True)
            for cls in (tag.get("class") or [])
        )
        print(f"\n=== {sample.word} [{sample.dictionary}] ===")
        print("Top tags:")
        for name, count in tags.most_common(args.limit):
            print(f"  <{name}> {count}")
        print("Top classes:")
        for name, count in classes.most_common(args.limit):
            print(f"  .{name} {count}")


def print_inspect(args: argparse.Namespace) -> None:
    path = args.file
    if not path.exists():
        path = args.samples / args.file
    if not path.exists():
        raise SystemExit(f"Sample not found: {args.file}")

    soup = soup_for(path)
    selectors = args.selector or [
        ".gramb", ".semb", ".ps", ".trg", ".exg", ".ex", ".trans",
        ".idm-g", ".pv-g", ".collins_en_cn.example", ".caption", ".st",
        "content", "type", "exp", "sample", "sl", "cn",
    ]

    print(f"File: {path}")
    for selector in selectors:
        nodes = safe_select(soup, selector)
        if not nodes:
            continue
        print(f"\n[{selector}] {len(nodes)} node(s)")
        for node in nodes[: args.limit]:
            print(f"  {text_of(node)}")
        if len(nodes) > args.limit:
            print(f"  ... {len(nodes) - args.limit} more")


def print_block_check(
    block_name: str,
    rule: dict[str, Any],
    parents: list[Any],
    depth: int,
    failures: list[str] | None = None,
) -> None:
    indent = "  " * depth
    selector = rule.get("select", "")
    nodes = [node for parent in parents for node in safe_select(parent, selector, failures)]
    print(f"{indent}- {block_name} ({rule.get('kind', 'block')}): {selector!r} -> {len(nodes)}")

    for field, field_rule in sorted((rule.get("fields") or {}).items()):
        parts = []
        for source in field_sources(field_rule):
            selector = source_selector(source)
            count = len(nodes) if selector == "" else sum(len(safe_select(node, selector, failures)) for node in nodes)
            parts.append(f"{source!r} -> {count}")
        print(f"{indent}  field {field}: " + "; ".join(parts))

    for child_name, child_rule in sorted((rule.get("blocks") or {}).items()):
        print_block_check(child_name, child_rule, nodes, depth + 1, failures)


def print_rule_check(args: argparse.Namespace) -> None:
    rules = load_json(args.rules)
    dictionaries = rules.get("dictionaries", {})
    samples = sample_files(args.samples)
    failures: list[str] = []
    if not samples:
        print(f"No HTML samples found in {args.samples}")
        if args.strict:
            raise SystemExit(1)
        return

    matched = 0
    for sample in samples:
        rule = dictionaries.get(sample.dictionary)
        if not rule:
            continue
        matched += 1
        soup = soup_for(sample.path)
        print(f"\n=== {sample.word} [{sample.dictionary}] ===")
        print(f"mode: {rule.get('mode')}")

        headword = rule.get("headword")
        if headword:
            count = len(safe_select(soup, headword, failures))
            print(f"headword {headword!r} -> {count}")
            if args.strict and count == 0:
                failures.append(f"{sample.path.name}: headword selector {headword!r} matched 0 nodes")

        if rule.get("mode") == "sequential":
            sequential = rule.get("sequential") or {}
            root_selector = sequential.get("root")
            roots = safe_select(soup, root_selector, failures) if root_selector else [soup]
            print(f"root {root_selector!r} -> {len(roots)}")
            if args.strict and not roots:
                failures.append(f"{sample.path.name}: root selector {root_selector!r} matched 0 nodes")
            for field in ["pos", "definition", "example", "exampleText", "exampleTranslation", "phrase", "phraseText", "phraseDefinition", "phraseExample", "phraseExampleText", "phraseExampleTranslation"]:
                selector = sequential.get(field)
                if selector:
                    count = sum(len(safe_select(root, selector, failures)) for root in roots)
                    print(f"{field} {selector!r} -> {count}")
                    if args.strict and field in {"pos", "definition"} and count == 0:
                        failures.append(f"{sample.path.name}: required sequential selector {field}={selector!r} matched 0 nodes")
        else:
            for block_name, block_rule in sorted((rule.get("blocks") or {}).items()):
                print_block_check(block_name, block_rule, [soup], 1, failures if args.strict else None)

    if matched == 0:
        print("No sample filenames matched dictionary names in the rules file.")
        if args.strict:
            raise SystemExit(1)

    if args.strict and failures:
        print("\nStrict check failed:")
        for failure in failures:
            print(f"  - {failure}")
        raise SystemExit(1)


def extract_samples(args: argparse.Namespace) -> None:
    dump = load_json(args.dump)
    args.output.mkdir(parents=True, exist_ok=True)
    seen: set[tuple[str, str]] = set()
    written = 0

    for index, item in enumerate(dump):
        word = item.get("word", "")
        dictionary = item.get("dictionary", "Unknown")
        html = item.get("rawHTML", "")
        key = (word, dictionary)
        if not args.all_records and key in seen:
            continue
        seen.add(key)

        suffix = f"__{index}" if args.all_records else ""
        filename = f"{sanitize_filename(word)}__{sanitize_filename(dictionary)}{suffix}.html"
        (args.output / filename).write_text(html, encoding="utf-8")
        written += 1

    print(f"Wrote {written} sample(s) to {args.output}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Inspect Lexica HTML samples and extraction rules.")
    parser.add_argument("--samples", type=Path, default=DEFAULT_SAMPLES, help="HTML sample directory.")
    subparsers = parser.add_subparsers(dest="command", required=True)

    samples_cmd = subparsers.add_parser("samples", help="List captured HTML samples.")
    samples_cmd.set_defaults(func=print_samples)

    inventory_cmd = subparsers.add_parser("inventory", help="Show tag/class inventory for samples.")
    inventory_cmd.add_argument("--limit", type=int, default=12)
    inventory_cmd.set_defaults(func=print_inventory)

    inspect_cmd = subparsers.add_parser("inspect", help="Inspect useful selectors in one sample.")
    inspect_cmd.add_argument("file", type=Path)
    inspect_cmd.add_argument("--selector", action="append", help="Selector to inspect; repeatable.")
    inspect_cmd.add_argument("--limit", type=int, default=5)
    inspect_cmd.set_defaults(func=print_inspect)

    check_cmd = subparsers.add_parser("check-rules", help="Count rule selector matches against samples.")
    check_cmd.add_argument("--rules", type=Path, default=DEFAULT_RULES)
    check_cmd.add_argument("--strict", action="store_true", help="Exit nonzero on missing samples, invalid selectors, or missing required top-level matches.")
    check_cmd.set_defaults(func=print_rule_check)

    extract_cmd = subparsers.add_parser("extract-samples", help="Extract data/dict_dump.json into HTML samples.")
    extract_cmd.add_argument("--dump", type=Path, default=DEFAULT_DUMP)
    extract_cmd.add_argument("--output", type=Path, default=DEFAULT_SAMPLES)
    extract_cmd.add_argument("--all-records", action="store_true", help="Write every record, not just first per word/dictionary.")
    extract_cmd.set_defaults(func=extract_samples)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
