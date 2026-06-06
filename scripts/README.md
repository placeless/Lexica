# Lexica Script Tools

Use these scripts to capture dictionary HTML, inspect structure, and improve `config/rules.json`.

## Config Improvement Loop

1. Capture live HTML from installed macOS dictionaries:

   ```bash
   swift scripts/debug_entry.swift apple make correr
   ```

2. Inspect the captured samples:

   ```bash
   uv run scripts/config_tool.py samples
   uv run scripts/config_tool.py inventory
   uv run scripts/config_tool.py inspect 'apple__柯林斯高阶英汉双解学习词典.html'
   ```

3. Check how current rules match samples:

   ```bash
   uv run scripts/config_tool.py check-rules --rules config/rules.json
   uv run scripts/config_tool.py check-rules --rules config/rules.json --strict
   ```

4. Edit `config/rules.json`, then validate:

   ```bash
   swift run LexicaFixtureCheck
   swift run lexica apple --config config/rules.json
   ```

## Tool Map

| Script | Purpose |
|---|---|
| `config_tool.py` | Main offline inspection tool for samples, selector inventory, and rule match counts. |
| `debug_entry.swift` | Captures first live HTML record per word/dictionary into `data/html_samples/`. |
| `dump_dicts.swift` | Captures a broader hardcoded corpus into `data/dict_dump.json`. |
| `analyze_entries.py` | Legacy quick class summary for all samples. Prefer `config_tool.py inventory`. |
| `analyze_entry.py` | Legacy single-sample selector probe. Prefer `config_tool.py inspect`. |
| `analyze_dump.py` | Legacy dump-level class/tag summary. |
| `inspect_semb.py` | Legacy Oxford `.semb` child inspector. |

To turn a full dump into individual sample files:

```bash
uv run scripts/config_tool.py extract-samples --dump data/dict_dump.json
```
