---
name: lexica-config
description: Use when improving Lexica dictionary extraction rules, analyzing macOS Dictionary HTML samples, debugging selector coverage, or changing config/rules.json for container/sequential parsing.
---

# Lexica Config

When changing `config/rules.json`, use the local scripts as measurement tools before and after edits.

## Workflow

1. Capture or refresh samples when needed:

   ```bash
   swift scripts/debug_entry.swift apple make correr
   ```

2. Inspect available samples and HTML structure:

   ```bash
   uv run scripts/config_tool.py samples
   uv run scripts/config_tool.py inventory
   uv run scripts/config_tool.py inspect '<sample.html>'
   ```

3. Measure rule coverage before editing:

   ```bash
   uv run scripts/config_tool.py check-rules --rules config/rules.json
   ```

4. Edit `config/rules.json` conservatively. Prefer generic `container` or `sequential` rules over dictionary-specific parser code.

5. Validate with:

   ```bash
   swift run LexicaFixtureCheck
   swift run lexica <word> --config config/rules.json
   ```

## Heuristics

- For classed hierarchical HTML, use `container`.
- For flat sibling streams where POS/definition/example appear in order, use `sequential`.
- Prefer block-local selectors like `self .trg`; use `closest(...)` only for inherited context such as Oxford POS groups.
- Use source arrays for fallbacks when a field appears in several possible locations.
- Unknown fields are fine in JSON output; Alfred only renders known projected fields.
