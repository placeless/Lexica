# AGENTS.md — Developer Guide

## Architecture

```
┌─────────────┐    ┌──────────────┐    ┌────────────────────────────────┐
│ lexica      │    │ LexicaAlfred │    │  macOS Dictionary Services     │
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
        │ container/sequential│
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
| `Sources/LexicaCore/DomainModel.swift` | `DictionaryEntry`, `ExtractedBlock`, `MatchKind` — generic output types, all Codable |
| `Sources/LexicaCore/LexicaEngine.swift` | Core engine: DCS API calls, parser orchestration, result merging |
| `Sources/LexicaCore/EntryParser.swift` | SwiftSoup parser for `container` and `sequential` rules |
| `Sources/LexicaCore/ConfigLoader.swift` | JSON config loader |
| `Sources/LexicaCore/RuleModel.swift` | `LexicaConfig`, `ExtractionRule`, `ParseMode` — configuration schema |
| `Sources/LexicaCore/AlfredRenderer.swift` | Formats entries into Alfred Text View JSON with POS grouping |
| `config/rules.json` | Reference config for three dictionaries |
| `Sources/lexica/LexicaCommand.swift` | ArgumentParser entry point |
| `Sources/LexicaAlfred/main.swift` | Alfred Script Filter entry point |

All products share the same default config loading path in `ConfigLoader`: executable-adjacent `rules.json` is the bundled base, and `~/.config/lexica/rules.json` overrides matching dictionary keys while preserving unmentioned base dictionaries. If the bundled file is missing, the user config can load as a complete config. Explicit `--config` paths are full replacements and bypass default loading.

## Parse Modes

### `container`

Uses CSS selectors to extract repeatable blocks and fields. Best for dictionaries with classed, hierarchical layouts (Oxford, Collins). Supports:

- Nested blocks such as senses, examples, and phrases
- Relative field sources such as `self .trg`, `closest(.gramb) .x_xdh`, `previousSibling .label`, and `document .hw`
- Ordered field fallbacks
- Node removal for cleanup before field extraction

### `sequential`

A flat state machine that iterates direct children of `<content>`. Tags `<type>` (POS), `<exp>` (definition), and `<sample>` (example with `<sl>`/`<cn>` children) appear as sibling elements in sequence. Each new `<type>` or `<exp>` flushes the previous accumulated sense. Used by the Spanish–Chinese dictionary. It emits the same generic `ExtractedBlock` model as `container`.

## Data Flow

```
User types "run"
       │
       ▼
lexica / LexicaAlfred parses input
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
                         ├── container: repeatable block extraction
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
| `scripts/config_tool.py` | Main offline config tool: lists samples, inventories tags/classes, inspects selectors, extracts dump samples, and checks rule selector coverage. |
| `scripts/dump_dicts.swift` | Runs a hardcoded word list through all system dictionaries, dumps raw HTML as JSON. Used to capture test fixtures. |
| `scripts/analyze_entries.py` | Scans `data/html_samples/`, prints unique CSS class/tag combos per word/dictionary pair. Essential for reverse-engineering selectors. |
| `scripts/analyze_dump.py` | Reads `data/dict_dump.json` and helps inspect the raw dump structure. |
| `scripts/analyze_entry.py` | Inspects a single entry from the dump. |
| `scripts/debug_entry.swift` | Swift helper for debugging a specific dictionary entry. |
| `scripts/inspect_semb.py` | Inspects `.semb` (sense block) structure from Oxford dictionary HTML. |
| `swift run LexicaFixtureCheck` | Runs static parser fixtures for Oxford, Collins, Spanish sequential parsing, phrases, and fallback fields. |

## Testing

The Swift test target currently contains a placeholder, and `LexicaFixtureCheck` provides static parser checks without live DCS access. Real tests would benefit from mocking the DCS\* API layer or expanding fixture coverage from `data/html_samples/`.

## Release Automation Policy

When work touches packaging, versioning, CI, release docs, Alfred workflow metadata, or anything that should ship to users, keep the release procedure current automatically.

Preferred release model:

1. CI runs on normal pushes and pull requests.
2. Official releases are tag-driven from tags matching `v*`.
3. GitHub Actions builds the Alfred workflow with `./scripts/build-alfred-workflow.sh`.
4. The release artifact is `dist/Lexica.alfredworkflow`.
5. GitHub Releases should upload the `.alfredworkflow` file directly.

The intended workflows are:

- `.github/workflows/ci.yml` for regular validation.
- `.github/workflows/release.yml` for tag-triggered release packaging.

CI should prefer committed Swift checks that work from a clean checkout:

```bash
swift test
swift run LexicaFixtureCheck
```

Do not require `scripts/config_tool.py check-rules` in GitHub CI unless the workflow also commits or generates the needed HTML samples first. The Python scripts under `scripts/` are helper tools for local rule exploration; `check-rules --strict` depends on generated `data/html_samples/` content that is not committed.

Release workflow should run on pushed tags:

```yaml
on:
  push:
    tags:
      - 'v*'
```

and should have `contents: write` permission so it can create a GitHub Release and upload `dist/*.alfredworkflow`.

Version stamping priority for the Alfred workflow should remain:

1. `LEXICA_WORKFLOW_VERSION` environment variable.
2. Current Git tag, when building exactly from a release tag.
3. `YYYYMMDD` fallback for local/manual builds.

If any of those files or behaviors are missing when doing related release work, add or repair them as part of the task unless the user asks not to.

## Common Workflows

**Improve extraction rules**

1. Capture samples with `swift scripts/debug_entry.swift apple make correr`.
2. Inspect samples with `uv run scripts/config_tool.py samples`, `inventory`, and `inspect`.
3. Measure current selector coverage with `uv run scripts/config_tool.py check-rules --rules config/rules.json`.
4. Edit `config/rules.json`.
5. Validate with `swift run LexicaFixtureCheck` and `swift run lexica <word> --config config/rules.json`.

**Add a new dictionary**

1. `swift scripts/dump_dicts.swift` — capture raw HTML for sample words.
2. Save interesting HTML to `data/html_samples/{word}__{dict}.html`.
3. `python3 scripts/analyze_entries.py` — inspect the HTML structure.
4. Add an `ExtractionRule` to `rules.json`.
5. `swift run LexicaFixtureCheck` — check static parser behavior.
6. `swift run lexica <word> --config config/rules.json` — test live extraction.

**Build for release**

```bash
swift build -c release
```

**Run locally**

```bash
swift run lexica <word> --config config/rules.json
swift run lexica <word> --config config/rules.json --alfred
```

## Building the Alfred Workflow

The `scripts/build-alfred-workflow.sh` script compiles the release binary, stages rules.json alongside the binary and `info.plist`, and packages everything into a distributable `.alfredworkflow` file.

```
scripts/
  build-alfred-workflow.sh   compiles, stages, zips
AlfredWorkflow/
  info.plist                 workflow metadata + Text View definition
  icon.png                   optional — add your own 256×256 PNG
build/                       staging directory (gitignored)
dist/                        final artifact (gitignored)
```

The Text View in the workflow invokes the bundled binary directly:

```
LexicaAlfred
```

The workflow keyword defaults to `def`. Change it by editing `AlfredWorkflow/info.plist` before building. The build script stamps the workflow version as `YYYYMMDD`; override with `LEXICA_WORKFLOW_VERSION=20260606`.

**Build:**

```bash
./scripts/build-alfred-workflow.sh
# → dist/Lexica.alfredworkflow
```

**Test:**

- The build script validates that the binary, rules.json, and info.plist are all present in the staging directory before packaging.
- Double-click `dist/Lexica.alfredworkflow` to install it into Alfred.
- Type `def <word>` in Alfred to search.
