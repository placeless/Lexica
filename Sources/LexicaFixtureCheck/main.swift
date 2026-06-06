import Foundation
import LexicaCore

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        print("FAIL: \(message)")
        exit(1)
    }
}

func projectRoot() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
}

let configURL = projectRoot().appendingPathComponent("config/rules.json")
let config = try ConfigLoader.load(from: configURL)
let parser = EntryParser()

let oxfordRule = config.dictionaries["牛津英汉汉英词典"]!
let oxfordHTML = """
<html>
  <body>
    <span class="hw">make</span>
    <div class="gramb">
      <span class="x_xdh"><span class="ps">verb</span><span class="infg">past tense made</span></span>
      <div class="semb">
        <span class="trg">to create something</span>
        <div class="exg"><span class="ex">She made a cake.</span><span class="trans">她做了一个蛋糕。</span></div>
        <div class="idm-g">
          <span class="idm">make up</span>
          <span class="trg">to invent a story</span>
          <div class="exg"><span class="ex">He made it up.</span><span class="trans">他编造了这件事。</span></div>
        </div>
      </div>
      <div class="semb">
        <span class="trg">to cause something to happen</span>
      </div>
    </div>
    <div class="pvsec">
      <span class="pvg"><span class="pv">make after</span></span>
      <div class="gramb">
        <span class="x_xdh"><span class="ps">transitive verb</span><span class="infg">past tense made</span></span>
        <div class="semb">
          <span class="trg">to chase someone</span>
          <div class="exg"><span class="ex">He made after them.</span><span class="trans">他追赶他们。</span></div>
        </div>
      </div>
    </div>
    <div class="gramb">
      <span class="x_xdh">noun</span>
      <div class="semb">
        <span class="trg">a brand or type of product</span>
      </div>
    </div>
  </body>
</html>
"""
let oxfordEntry = try parser.parse(html: oxfordHTML, word: "make", dictionaryName: "牛津英汉汉英词典", rule: oxfordRule)!
let oxfordSenses = oxfordEntry.blocks.filter { $0.kind == "sense" }
check(oxfordSenses.count == 3, "Oxford should extract three senses")
check(oxfordSenses[0].firstValue(for: "pos") == "verb", "Oxford first sense should inherit verb POS")
check(oxfordSenses[1].firstValue(for: "pos") == "verb", "Oxford second sense should inherit verb POS")
check(oxfordSenses[2].firstValue(for: "pos") == "noun", "Oxford noun sense should inherit nearest noun POS")
check(oxfordSenses[0].firstValue(for: "pos")?.contains("made") == false, "Oxford inherited POS should hide inflection text")
check(oxfordSenses[0].firstValue(for: "definition") == "to create something", "Oxford parent sense should not absorb nested phrase definition")
check(oxfordSenses[0].childBlocks(kind: "example").count == 1, "Oxford phrase example should not be duplicated as a direct sense example")
check(oxfordSenses[0].childBlocks(kind: "phrase").first?.firstValue(for: "text") == "make up", "Oxford should extract phrase text")
check(oxfordSenses[0].childBlocks(kind: "phrase").first?.childBlocks(kind: "example").first?.firstValue(for: "translation") == "他编造了这件事。", "Oxford phrase should extract nested example")
let oxfordPhrasalVerb = oxfordEntry.blocks.filter { $0.kind == "phrase" }.first { $0.firstValue(for: "text") == "make after" }
check(oxfordPhrasalVerb?.childBlocks(kind: "sense").first?.firstValue(for: "pos") == "transitive verb", "Oxford phrasal verb should extract nested POS without inflection")
check(oxfordPhrasalVerb?.childBlocks(kind: "sense").first?.childBlocks(kind: "example").first?.firstValue(for: "translation") == "他追赶他们。", "Oxford phrasal verb should extract nested examples")

let collinsRule = config.dictionaries["柯林斯高阶英汉双解学习词典"]!
let collinsHTML = """
<html>
  <body>
    <span class="word_key">make</span>
    <div class="collins_en_cn example">
      <span class="st">verb</span>
      <span class="caption">If you make something, you create it.</span>
      <ul>
        <li><p>He made dinner.</p><p>他做了晚饭。</p></li>
      </ul>
    </div>
  </body>
</html>
"""
let collinsEntry = try parser.parse(html: collinsHTML, word: "make", dictionaryName: "柯林斯高阶英汉双解学习词典", rule: collinsRule)!
let collinsSense = collinsEntry.blocks.first!
check(collinsSense.kind == "sense", "Collins should extract a sense block")
check(collinsSense.firstValue(for: "definition") == "If you make something, you create it.", "Collins should extract definition")
check(collinsSense.childBlocks(kind: "example").first?.firstValue(for: "text") == "He made dinner.", "Collins should extract example text")

let spanishRule = config.dictionaries["Español-Chino"]!
let spanishHTML = """
<d:entry d:title="correr">
  <content>
    <type>verbo</type>
    <exp>ir deprisa</exp>
    <sample><sl>Corre rapido.</sl><cn>他跑得很快。</cn></sample>
    <exp>fluir un liquido</exp>
    <expr>
      <phrase>
        <hwphr>a todo correr</hwphr>
        <exp>a toda velocidad</exp>
        <sample><sl>Salio a todo correr.</sl><cn>他飞快地出去了。</cn></sample>
      </phrase>
    </expr>
  </content>
  <div class="conj-section"><table class="rae-table"><tr><td>corro corres corre</td></tr></table></div>
</d:entry>
"""
let spanishEntry = try parser.parse(html: spanishHTML, word: "correr", dictionaryName: "Español-Chino", rule: spanishRule)!
let spanishSenses = spanishEntry.blocks.filter { $0.kind == "sense" }
check(spanishSenses.count == 2, "Spanish sequential parser should emit two ordinary senses")
check(spanishSenses[0].firstValue(for: "pos") == "verbo", "Spanish sense should keep current POS")
check(spanishSenses[0].childBlocks(kind: "example").first?.firstValue(for: "translation") == "他跑得很快。", "Spanish example should include translation")
let spanishPhrase = spanishEntry.blocks.first { $0.kind == "phrase" }
check(spanishPhrase?.firstValue(for: "text") == "a todo correr", "Spanish phrase should extract phrase text")
check(spanishPhrase?.childBlocks(kind: "sense").first?.firstValue(for: "definition") == "a toda velocidad", "Spanish phrase should extract nested sense")
check(spanishPhrase?.childBlocks(kind: "sense").first?.childBlocks(kind: "example").first?.firstValue(for: "translation") == "他飞快地出去了。", "Spanish phrase should extract nested example")
check(spanishEntry.fields["conjugation"] == ["corro corres corre"], "Spanish entry should extract conjugation field")

let fallbackRule = ExtractionRule(
    mode: .container,
    headword: nil,
    fields: nil,
    blocks: [
        "items": BlockRule(
            kind: "sense",
            select: ".item",
            fields: [
                "definition": FieldRule(sources: ["self .missing", "self .value"])
            ]
        )
    ],
    sequential: nil
)
let fallbackEntry = try parser.parse(
    html: "<div class='item'><span class='value'>fallback worked</span></div>",
    word: "fallback",
    dictionaryName: "Fixture",
    rule: fallbackRule
)!
check(fallbackEntry.blocks.first?.firstValue(for: "definition") == "fallback worked", "Field sources should fall back to the first non-empty source")

let overrideDir = FileManager.default.temporaryDirectory
    .appendingPathComponent("LexicaFixtureCheck-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: overrideDir, withIntermediateDirectories: true)
let baseConfigURL = overrideDir.appendingPathComponent("base-rules.json")
let userConfigURL = overrideDir.appendingPathComponent("user-rules.json")

let baseRules = """
{
  "dictionaries": {
    "Oxford": {
      "mode": "container",
      "headword": ".base",
      "blocks": {
        "items": {
          "kind": "sense",
          "select": ".base-sense",
          "fields": {
            "definition": "self .base-def"
          }
        }
      }
    },
    "Collins": {
      "mode": "container",
      "headword": ".collins",
      "blocks": {
        "items": {
          "kind": "sense",
          "select": ".collins-sense",
          "fields": {
            "definition": "self .collins-def"
          }
        }
      }
    }
  },
  "fallback": {
    "mode": "container",
    "blocks": {
      "items": {
        "kind": "sense",
        "select": ".fallback",
        "fields": {
          "definition": "self .base-fallback"
        }
      }
    }
  }
}
"""

let userRules = """
{
  "dictionaries": {
    "Oxford": {
      "mode": "container",
      "headword": ".user",
      "blocks": {
        "items": {
          "kind": "sense",
          "select": ".user-sense",
          "fields": {
            "definition": "self .user-def"
          }
        }
      }
    }
  },
  "fallback": {
    "mode": "container",
    "blocks": {
      "items": {
        "kind": "sense",
        "select": ".fallback",
        "fields": {
          "definition": "self .user-fallback"
        }
      }
    }
  }
}
"""

try baseRules.write(to: baseConfigURL, atomically: true, encoding: .utf8)
try userRules.write(to: userConfigURL, atomically: true, encoding: .utf8)

let layeredConfig = try ConfigLoader.loadDefault(
    bundledConfigURL: baseConfigURL,
    userConfigURL: userConfigURL
)
check(layeredConfig.dictionaries.count == 2, "Partial user config should preserve base dictionaries")
check(layeredConfig.dictionaries["Oxford"]?.headword == ".user", "User dictionary rule should override matching base rule")
check(layeredConfig.dictionaries["Collins"]?.headword == ".collins", "Base dictionary rule should remain when user does not override it")
check(layeredConfig.fallback?.blocks?["items"]?.fields?["definition"]?.sources == ["self .user-fallback"], "User fallback should override base fallback")

let baseOnlyConfig = try ConfigLoader.loadDefault(
    bundledConfigURL: baseConfigURL,
    userConfigURL: overrideDir.appendingPathComponent("missing-user-rules.json")
)
check(baseOnlyConfig.dictionaries.count == 2, "Missing user config should load bundled config unchanged")

let userOnlyConfig = try ConfigLoader.loadDefault(
    bundledConfigURL: overrideDir.appendingPathComponent("missing-bundled-rules.json"),
    userConfigURL: userConfigURL
)
check(userOnlyConfig.dictionaries.count == 1, "User config should load when bundled config is missing")
check(userOnlyConfig.dictionaries["Oxford"]?.headword == ".user", "User-only config should be usable as a complete config")

let bundledURL = ConfigLoader.defaultBundledConfigURL(
    executablePath: "/project/.build/release/lexica"
)?.path
check(bundledURL == "/project/.build/release/rules.json", "Bundled config should be looked up beside the executable")

print("Fixture checks passed.")
