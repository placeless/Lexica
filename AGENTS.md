# AGENTS.md — Developer Guide

## Architecture

```
┌─────────────┐    ┌──────────────┐    ┌────────────────────────────────┐
│ LexicaCLI   │    │ LexicaAlfred │    │  macOS Dictionary Services     │
│ (Argument-  │    │ (Alfred TV   │    │  (DCS* private Core Services)  │
│  Parser)    │    │  format)     │    │                                │
└──────┬──────┘    └──────┬───────┘    └──────────────┬─────────────────┘
       │                  │                            │
       └────────┬─────────┘                            │
                │                                      │
        ┌───────▼──────────┐        ┌──────────────────┘
        │  LexicaEngine     │────────  DCSGetActiveDictionaries()
        │  search(word:)    │        DCSCopyRecordsForSearchString()
        └───────┬───────────┘        DCSRecordCopyData()
                │
        ┌───────▼───────────┐
        │  HTML Parser       │
        │  (SwiftSoup)       │
        │  css / sequential  │
        └───────┬───────────-┘
                │
        ┌───────▼───────────┐
        │  ExtractionRule    │ ◄── rules.json
        │  (per-dictionary   │
        │   selectors/scan   │
        │   rules)           │
        └────────────────────┘
```

## Key Files

| File | Purpose |
|---|---|
| `Sources/LexicaCore/DomainModel.swift` | `DictionaryEntry`, `Sense`, `Example`, `MatchKind` — canonical output types, all Codable |
| `Sources/LexicaCore/LexicaEngine.swift` | Core engine: DCS API calls, HTML routing, both parse-mode implementations |
| `Sources/LexicaCore/ConfigLoader.swift` | JSON config loader (user path → bundle fallback) |
| `Sources/LexicaCore/RuleModel.swift` | `LexicaConfig`, `ExtractionRule`, `ParseMode` — configuration schema |
| `Sources/LexicaCore/AlfredRenderer.swift` | Formats entries into Alfred Text View JSON with POS grouping |
| `Sources/LexicaCore/Resources/rules.json` | Ship-with-bundle extraction rules for three dictionaries |
| `Sources/LexicaCLI/LexicaCommand.swift` | ArgumentParser entry point |
| `Sources/LexicaAlfred/main.swift` | Alfred Script Filter entry point |

## Parse Modes

### `css` (default)

Uses CSS selectors against the full HTML document. Best for dictionaries with classed, hierarchical layouts (Oxford, Collins). Supports:

- Sense container selection with optional fallback container
- Part-of-speech extraction (local and global)
- Example extraction with source/target language selectors
- Conjugation table extraction
- Node removal for cleanup (pronunciation, audio, metadata)

### `sequential`

A flat state machine that iterates direct children of `<content>`. Tags `<type>` (POS), `<exp>` (definition), and `<sample>` (example with `<sl>`/`<cn>` children) appear as sibling elements in sequence. Each new `<type>` or `<exp>` flushes the previous accumulated sense. Used by the Spanish–Chinese dictionary.

## Data Flow

```
User types "run"
       │
       ▼
LexicaCLI / LexicaAlfred parses input
       │
       ▼
LexicaEngine.search("run")
       │
       ├── DCSGetActiveDictionaries() → array of dict refs
       │
       ├── For each dict with a rule in rules.json:
       │     ├── DCSCopyRecordsForSearchString(dict, "run", 0, 20)  → exact matches
       │     └── DCSCopyRecordsForSearchString(dict, "run", 1, 20)  → prefix fallback
       │
       └── For each record:
             └── DCSRecordCopyData(record, 0) → raw HTML
                   └── parseHTML(html, rule) → DictionaryEntry
                         ├── css: SwiftSoup CSS selectors against full doc
                         └── sequential: child-node state machine on <content>
       │
       ▼
Merge entries sharing (dictName, word)
       │
       ▼
JSON encoder / AlfredRenderer → stdout
```

## Development Scripts

| Script | What it does |
|---|---|
| `scripts/dump_dicts.swift` | Runs a hardcoded word list through all system dictionaries, dumps raw HTML as JSON. Used to capture test fixtures. |
| `scripts/analyze_entries.py` | Scans `data/html_samples/`, prints unique CSS class/tag combos per word/dictionary pair. Essential for reverse-engineering selectors. |
| `scripts/analyze_dump.py` | Reads `data/dict_dump.json` and helps inspect the raw dump structure. |
| `scripts/analyze_entry.py` | Inspects a single entry from the dump. |
| `scripts/debug_entry.swift` | Swift helper for debugging a specific dictionary entry. |
| `scripts/inspect_semb.py` | Inspects `.semb` (sense block) structure from Oxford dictionary HTML. |

## Testing

Currently one placeholder test at `Tests/LexicaCoreTests/DummyTest.swift`. Real tests would benefit from mocking the DCS\* API layer or testing the HTML parsers directly with known HTML strings from `data/html_samples/`.

## Common Workflows

**Add a new dictionary**

1. `swift scripts/dump_dicts.swift` — capture raw HTML for sample words.
2. Save interesting HTML to `data/html_samples/{word}__{dict}.html`.
3. `python3 scripts/analyze_entries.py` — inspect the HTML structure.
4. Add an `ExtractionRule` to `rules.json`.
5. `swift run lexica <word>` — test the extraction.

**Build for release**

```bash
swift build -c release
```

**Run locally**

```bash
swift run lexica <word>
swift run lexica <word> --alfred
```

## Building the Alfred Workflow

The `scripts/build-alfred-workflow.sh` script compiles the release binary, stages rules.json alongside the binary and `info.plist`, and packages everything into a distributable `.alfredworkflow` file.

```
scripts/
  build-alfred-workflow.sh   compiles, stages, zips
AlfredWorkflow/
  info.plist                 workflow metadata + Script Filter definition
  icon.png                   optional — add your own 256×256 PNG
build/                       staging directory (gitignored)
dist/                        final artifact (gitignored)
```

The Script Filter in the workflow invokes the bundled binary directly:

```
./LexicaAlfred "{query}"
```

The workflow keyword defaults to `dict`. Change it by editing `AlfredWorkflow/info.plist` before building.

**Build:**

```bash
./scripts/build-alfred-workflow.sh
# → dist/Lexica.alfredworkflow
```

**Test:**

- The build script validates that the binary, rules.json, and info.plist are all present in the staging directory before packaging.
- Double-click `dist/Lexica.alfredworkflow` to install it into Alfred.
- Type `dict <word>` in Alfred to search.
