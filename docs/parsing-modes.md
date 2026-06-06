# Parsing Modes

Lexica turns raw macOS Dictionary HTML into a generic `DictionaryEntry`:

```json
{
  "word": "make",
  "dictionaryName": "Example Dictionary",
  "fields": {
    "pronunciation": ["..."]
  },
  "blocks": [
    {
      "kind": "sense",
      "fields": {
        "pos": ["verb"],
        "definition": ["to create or produce something"]
      },
      "blocks": [
        {
          "kind": "example",
          "fields": {
            "text": ["make a cake"],
            "translation": ["to make a cake"]
          },
          "blocks": []
        }
      ]
    }
  ],
  "matchKind": "exact"
}
```

The parser is data-driven by `config/rules.json`. Each dictionary name maps to an
`ExtractionRule`, and each rule chooses one of two parsing modes:

- `container`: for classed, hierarchical HTML where repeated containers hold
  senses, examples, phrases, or other nested blocks.
- `sequential`: for flat streams of sibling elements where meaning comes from
  the order of tags, such as `<type>`, `<exp>`, and `<sample>`.

Each `DictionaryEntry` represents one parsed Dictionary Services record. The
engine removes exact duplicate records but does not merge distinct same-headword
records; Alfred groups those records visually at render time.

## Shared Rule Shape

Every dictionary rule can use these top-level keys:

```json
{
  "mode": "container",
  "headword": ".hw",
  "fields": {
    "pronunciation": "document .pron"
  },
  "blocks": {},
  "sequential": {}
}
```

| Key | Used by | Meaning |
| --- | --- | --- |
| `mode` | required | Either `container` or `sequential`. |
| `headword` | optional | Document-level CSS selector used to replace the searched word in output. |
| `fields` | optional | Entry-level field extraction rules. Values become `entry.fields`. |
| `blocks` | `container` | Recursive block extraction rules. Values become `entry.blocks`. |
| `sequential` | `sequential` | State-machine selectors for ordered sibling streams. |

If a rule produces no fields and no blocks, Lexica ignores that dictionary record.

## Field Sources

Fields are named arrays of strings. A field rule can be a single source string:

```json
"definition": "self .trg"
```

or an ordered fallback list:

```json
"pos": [
  "self .ps",
  "closest(.gramb) .ps",
  "closest(.gramb) .x_xdh"
]
```

Lexica tries sources in order and uses the first source that returns at least one
non-empty value. If one source matches multiple elements, all cleaned text values
are returned with duplicates removed.

Supported source scopes:

| Source | Meaning |
| --- | --- |
| `self <selector>` | Select within the current block, including the block element itself if it matches. |
| `document <selector>` | Select from the full parsed document. Useful for global fields. |
| `closest(<ancestor-selector>) <selector>` | Find the closest matching ancestor of the current block, then select within it. |
| `previousSibling <selector>` | Search previous sibling elements of the current block, nearest first. |

Use `self` for most block-local fields. Use `closest(...)` when a child block
inherits context from an enclosing group, such as a part-of-speech label attached
to an Oxford grammar block. Use `document` for entry-level metadata such as
conjugation tables or a shared headword.

## Container Mode

`container` mode extracts repeatable nested blocks with CSS selectors. It is best
for HTML where each sense, example, phrase, or section has a recognizable wrapper.

Example:

```json
{
  "mode": "container",
  "headword": ".hw",
  "blocks": {
    "senses": {
      "kind": "sense",
      "select": ".entry > .gramb > .semb",
      "remove": [".prx", "audio"],
      "fields": {
        "pos": ["self .ps", "closest(.gramb) .ps"],
        "definition": "self .trg",
        "usage": "self .reg, .lbl"
      },
      "blocks": {
        "examples": {
          "kind": "example",
          "select": ".exg",
          "fields": {
            "text": "self .ex",
            "translation": "self .trans"
          }
        }
      }
    }
  }
}
```

Each block rule supports:

| Key | Meaning |
| --- | --- |
| `kind` | Output block kind, such as `sense`, `example`, or `phrase`. |
| `select` | CSS selector for matching this block. Top-level blocks are selected from the document; nested blocks are selected within their parent block. |
| `remove` | Optional selectors removed from a cloned copy before field text is extracted. |
| `fields` | Field rules evaluated against the current block. |
| `blocks` | Nested block rules evaluated recursively. |

Container extraction order for each matched block:

1. Parse child blocks from the original matched element.
2. Clone the matched element.
3. Remove selectors listed in `remove`.
4. Also remove nested block selectors from the clone so parent fields do not
   accidentally absorb child example or phrase text.
5. Extract fields from the cleaned clone.
6. Emit the block if it has fields or child blocks.

This cleanup behavior is why a sense definition can use a broad selector while
examples remain separate child blocks.

## Sequential Mode

`sequential` mode walks a stream of elements in order and builds `sense` blocks
from parser state. It is best for dictionaries where the HTML is a flat sequence:

```html
<content>
  <type>verbo</type>
  <exp>correr</exp>
  <sample>
    <sl>Corre rapido.</sl>
    <cn>runs quickly</cn>
  </sample>
  <exp>funcionar</exp>
</content>
```

Example rule:

```json
{
  "mode": "sequential",
  "headword": "hw",
  "fields": {
    "conjugation": "document .conj-section .rae-table"
  },
  "sequential": {
    "root": "content",
    "directChildrenOnly": true,
    "pos": "type",
    "definition": "exp",
    "example": "sample",
    "exampleText": "sl",
    "exampleTranslation": "cn",
    "phrase": "expr phrase",
    "phraseText": "hwphr",
    "phraseDefinition": "exp",
    "phraseExample": "sample",
    "phraseExampleText": "sl",
    "phraseExampleTranslation": "cn",
    "remove": [".nav-links", "audio", ".conj-section"],
    "ignore": ".nav-links"
  }
}
```

Sequential keys:

| Key | Required | Meaning |
| --- | --- | --- |
| `root` | no | Root selector to scan. Defaults to `content`, then falls back to `<body>` if not found. |
| `directChildrenOnly` | no | When `true`, scan only root children. Defaults to `true`. When `false`, scan all descendants. |
| `pos` | yes | Selector marking a part-of-speech element. Starts a new POS group. |
| `definition` | yes | Selector marking a definition element. Starts a new sense. |
| `example` | no | Selector marking an example element attached to the current sense. |
| `exampleText` | no | Selector inside `example` for source example text. |
| `exampleTranslation` | no | Selector inside `example` for translated example text. |
| `phrase` | no | Selector for nested phrase containers to emit as top-level `phrase` blocks. |
| `phraseText` | no | Selector inside each phrase for the phrase heading text. |
| `phraseDefinition` | no | Selector for phrase sense definitions. |
| `phraseExample` | no | Selector for examples attached to a phrase sense. |
| `phraseExampleText` | no | Selector inside a phrase example for source text. Falls back to `exampleText` when omitted. |
| `phraseExampleTranslation` | no | Selector inside a phrase example for translated text. Falls back to `exampleTranslation` when omitted. |
| `remove` | no | Selectors removed from a cloned definition element before definition text is extracted. |
| `ignore` | no | Selector for elements that should be skipped while scanning. |

The state machine works like this:

1. Start with no current POS, definition, or examples.
2. When a `pos` element appears, flush the pending sense, then store its cleaned
   text as the current POS.
3. When a `definition` element appears, flush the pending sense, clean the
   definition element, and store its text as the current definition.
4. When an `example` element appears, extract `exampleText` and optional
   `exampleTranslation`, then attach it to the current pending sense.
5. Ignore elements matching `ignore`.
6. At the end of the scan, flush the final pending sense.

Sequential mode always emits ordinary definition blocks with `kind: "sense"`.
Each sense has a `definition` field, an optional `pos` field, and optional child
blocks with `kind: "example"`. When phrase selectors are configured, nested
phrase containers are also emitted as top-level `kind: "phrase"` blocks with a
`text` field and nested phrase `sense`/`example` blocks. Keep
`directChildrenOnly: true` for the ordinary stream when phrase definitions are
nested, otherwise nested phrase definitions can be mixed into normal senses.

## Choosing a Mode

Use `container` when:

- The HTML has repeatable wrapper nodes for senses, examples, phrases, or
  sections.
- Definitions and examples are nested inside a parent block.
- You can describe the output as recursive blocks selected with CSS.

Use `sequential` when:

- The HTML is mostly a flat list of sibling tags.
- A definition inherits the most recent POS from earlier in the stream.
- Examples immediately follow the definition they belong to.

When in doubt, inspect the sample HTML before editing rules. If the structure is
hierarchical, start with `container`. If the structure reads like a token stream,
start with `sequential`.

## Workflow For Adding Or Updating Rules

1. Capture or refresh samples when needed:

   ```bash
   swift scripts/debug_entry.swift apple make correr
   ```

2. List available samples and inspect structure:

   ```bash
   uv run scripts/config_tool.py samples
   uv run scripts/config_tool.py inventory
   uv run scripts/config_tool.py inspect data/html_samples/<sample>.html
   ```

3. Check current selector coverage:

   ```bash
   uv run scripts/config_tool.py check-rules --rules config/rules.json
   ```

4. Edit `config/rules.json`.

5. Validate fixture behavior:

   ```bash
   swift run LexicaFixtureCheck
   ```

6. Test a live lookup with the edited config:

   ```bash
   swift run lexica <word> --config config/rules.json
   swift run lexica <word> --config config/rules.json --alfred
   ```

## Practical Tips

- Keep selectors as local as possible. Prefer `self .definition` over
  `document .definition` inside blocks.
- Add `remove` selectors when parent text accidentally includes pronunciation,
  audio, labels, nested examples, or navigation controls.
- Use source arrays for real fallbacks, ordered from most precise to broadest.
- Keep block `kind` values generic. Alfred rendering already understands common
  projected fields on `sense`, `example`, and `phrase`.
- Unknown fields are still preserved in JSON output, even if Alfred does not
  render them specially.
- Prefer changing `rules.json` over adding dictionary-specific parser code.
