import Foundation
import Testing
@testable import LexicaCore

struct ParserFixtureTests {
    @Test func oxfordPhraseExampleIsNotDuplicatedAsSenseExample() throws {
        let config = try loadProjectConfig()
        let rule = try #require(config.dictionaries["牛津英汉汉英词典"])
        let html = """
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
            </div>
          </body>
        </html>
        """

        let parsedEntry = try EntryParser().parse(html: html, word: "make", dictionaryName: "牛津英汉汉英词典", rule: rule)
        let entry = try #require(parsedEntry)
        let sense = try #require(entry.blocks.first { $0.kind == "sense" })
        #expect(sense.firstValue(for: "definition") == "to create something")
        #expect(sense.childBlocks(kind: "example").compactMap { $0.firstValue(for: "text") } == ["She made a cake."])

        let phrase = try #require(sense.childBlocks(kind: "phrase").first)
        #expect(phrase.firstValue(for: "text") == "make up")
        #expect(phrase.firstValue(for: "definition") == "to invent a story")
        #expect(phrase.childBlocks(kind: "example").compactMap { $0.firstValue(for: "text") } == ["He made it up."])
    }

    @Test func containerSiblingBlocksAreOwnedByNearestMatchingRuleAndStayInDOMOrder() throws {
        let rule = ExtractionRule(
            mode: .container,
            blocks: [
                "parents": BlockRule(
                    kind: "parent",
                    select: ".parent",
                    blocks: [
                        "children": BlockRule(
                            kind: "child",
                            select: ".child",
                            fields: ["text": FieldRule(sources: ["self .label"])]
                        ),
                        "groups": BlockRule(
                            kind: "group",
                            select: ".group",
                            fields: ["text": FieldRule(sources: ["self .title"])],
                            blocks: [
                                "children": BlockRule(
                                    kind: "child",
                                    select: ".child",
                                    fields: ["text": FieldRule(sources: ["self .label"])]
                                )
                            ]
                        )
                    ]
                )
            ]
        )
        let html = """
        <div class="parent">
          <div class="child"><span class="label">first</span></div>
          <section class="group">
            <h2 class="title">group</h2>
            <div class="child"><span class="label">nested</span></div>
          </section>
          <div class="child"><span class="label">last</span></div>
        </div>
        """

        let parsedEntry = try EntryParser().parse(html: html, word: "fixture", dictionaryName: "Fixture", rule: rule)
        let entry = try #require(parsedEntry)
        let parent = try #require(entry.blocks.first)
        #expect(parent.blocks.map(\.kind) == ["child", "group", "child"])
        #expect(parent.blocks[0].firstValue(for: "text") == "first")
        #expect(parent.blocks[1].firstValue(for: "text") == "group")
        #expect(parent.blocks[1].childBlocks(kind: "child").first?.firstValue(for: "text") == "nested")
        #expect(parent.blocks[2].firstValue(for: "text") == "last")
    }

    @Test func spanishSequentialPhrasesAreExtractedWithoutLeakingIntoOrdinarySenses() throws {
        let config = try loadProjectConfig()
        let rule = try #require(config.dictionaries["Español-Chino"])
        let html = """
        <d:entry d:title="correr">
          <hw>correr</hw>
          <content>
            <type>intr.</type>
            <exp>run quickly</exp>
            <sample><sl>Corre rapido.</sl><cn>他跑得很快。</cn></sample>
            <expr>
              <phrase>
                <hwphr>a todo correr</hwphr>
                <exp>at full speed</exp>
                <sample><sl>Salio a todo correr.</sl><cn>他飞快地出去了。</cn></sample>
                <exp>in a hurry</exp>
              </phrase>
            </expr>
          </content>
        </d:entry>
        """

        let parsedEntry = try EntryParser().parse(html: html, word: "correr", dictionaryName: "Español-Chino", rule: rule)
        let entry = try #require(parsedEntry)
        let senses = entry.blocks.filter { $0.kind == "sense" }
        #expect(senses.count == 1)
        #expect(senses.first?.firstValue(for: "definition") == "run quickly")

        let phrase = try #require(entry.blocks.first { $0.kind == "phrase" })
        #expect(phrase.firstValue(for: "text") == "a todo correr")
        #expect(phrase.childBlocks(kind: "sense").compactMap { $0.firstValue(for: "definition") } == ["at full speed", "in a hurry"])
        #expect(phrase.childBlocks(kind: "sense").first?.childBlocks(kind: "example").first?.firstValue(for: "translation") == "他飞快地出去了。")
    }
}

struct ConfigLoaderTests {
    @Test func defaultLoadingLayersUserRulesOverBundledRules() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LexicaCoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let baseURL = tempDir.appendingPathComponent("base-rules.json")
        let userURL = tempDir.appendingPathComponent("user-rules.json")
        try """
        {
          "dictionaries": {
            "Oxford": {"mode": "container", "headword": ".base"},
            "Collins": {"mode": "container", "headword": ".collins"}
          },
          "fallback": {"mode": "container", "headword": ".base-fallback"}
        }
        """.write(to: baseURL, atomically: true, encoding: .utf8)
        try """
        {
          "dictionaries": {
            "Oxford": {"mode": "container", "headword": ".user"}
          },
          "fallback": {"mode": "container", "headword": ".user-fallback"}
        }
        """.write(to: userURL, atomically: true, encoding: .utf8)

        let config = try ConfigLoader.loadDefault(bundledConfigURL: baseURL, userConfigURL: userURL)
        #expect(config.dictionaries.count == 2)
        #expect(config.dictionaries["Oxford"]?.headword == ".user")
        #expect(config.dictionaries["Collins"]?.headword == ".collins")
        #expect(config.fallback?.headword == ".user-fallback")
        #expect(ConfigLoader.defaultBundledConfigURL(executablePath: "/tmp/LexicaAlfred")?.path == "/tmp/rules.json")
    }
}

struct AlfredRendererTests {
    @Test func rendererProducesExpectedJSONShapes() throws {
        let empty = try decodeAlfred(AlfredRenderer.buildJSON(query: "", entries: []))
        #expect(empty.response == "Type a word to look up.")

        let miss = try decodeAlfred(AlfredRenderer.buildJSON(query: "zzz", entries: []))
        #expect(miss.footer == "No dictionaries matched.")

        let entry = DictionaryEntry(
            word: "run",
            dictionaryName: "Fixture",
            blocks: [ExtractedBlock(kind: "sense", fields: ["definition": ["move quickly"]])]
        )
        let success = try decodeAlfred(AlfredRenderer.buildJSON(query: "run", entries: [entry]))
        #expect(success.response.contains("move quickly"))
        #expect(success.footer == "Found: 1 exact matches")

        let error = try decodeAlfred(AlfredRenderer.buildErrorJSON(message: "No rules", footer: "Config"))
        #expect(error.response == "No rules")
        #expect(error.footer == "Config")
    }

    @Test func rendererGroupsSameHeadwordEntriesWithoutDroppingDistinctRecords() throws {
        let first = DictionaryEntry(
            word: "lead",
            dictionaryName: "Fixture",
            blocks: [
                ExtractedBlock(kind: "sense", fields: ["pos": ["noun"], "definition": ["a metal"]])
            ]
        )
        let second = DictionaryEntry(
            word: "lead",
            dictionaryName: "Fixture",
            blocks: [
                ExtractedBlock(kind: "sense", fields: ["pos": ["verb"], "definition": ["to guide"]])
            ]
        )

        let payload = try decodeAlfred(AlfredRenderer.buildJSON(query: "lead", entries: [first, second]))

        #expect(payload.response.components(separatedBy: "### lead").count - 1 == 1)
        #expect(payload.response.contains("a metal"))
        #expect(payload.response.contains("to guide"))
        #expect(payload.response.contains("\n***\n"))
        #expect(payload.footer == "Found: 2 exact matches")
    }

    @Test func rendererSeparatesSameHeadwordRecordsOnlyWhenBothHaveContent() throws {
        let emptyRecord = DictionaryEntry(word: "lead", dictionaryName: "Fixture", blocks: [])
        let visibleRecord = DictionaryEntry(
            word: "lead",
            dictionaryName: "Fixture",
            blocks: [
                ExtractedBlock(kind: "sense", fields: ["definition": ["to guide"]])
            ]
        )

        let payload = try decodeAlfred(AlfredRenderer.buildJSON(query: "lead", entries: [emptyRecord, visibleRecord]))

        #expect(payload.response.components(separatedBy: "### lead").count - 1 == 1)
        #expect(payload.response.contains("to guide"))
        #expect(!payload.response.contains("\n***\n"))
        #expect(payload.footer == "Found: 2 exact matches")
    }

    @Test func rendererUsesAlfredSafeExampleBullets() throws {
        let entry = DictionaryEntry(
            word: "Renaissance",
            dictionaryName: "Fixture",
            blocks: [
                ExtractedBlock(
                    kind: "sense",
                    fields: ["pos": ["proper noun"]],
                    blocks: [
                        ExtractedBlock(kind: "example", fields: ["text": ["the Renaissance"], "translation": ["文艺复兴"]]),
                        ExtractedBlock(kind: "example", fields: ["text": ["Renaissance art"], "translation": ["文艺复兴时期的艺术"]])
                    ]
                )
            ]
        )

        let payload = try decodeAlfred(AlfredRenderer.buildJSON(query: "renaissance", entries: [entry]))

        #expect(payload.response.contains("\n- the Renaissance 文艺复兴\n"))
        #expect(payload.response.contains("\n- Renaissance art 文艺复兴时期的艺术\n"))
        #expect(!payload.response.contains("\n  - the Renaissance"))
    }

    @Test func rendererDoesNotUseUnsupportedVisualIndentationForPhrases() throws {
        let entry = DictionaryEntry(
            word: "make",
            dictionaryName: "Fixture",
            blocks: [
                ExtractedBlock(
                    kind: "sense",
                    fields: ["definition": ["create"]],
                    blocks: [
                        ExtractedBlock(
                            kind: "phrase",
                            fields: ["text": ["make up"], "definition": ["invent"]],
                            blocks: [
                                ExtractedBlock(kind: "example", fields: ["text": ["He made it up."]])
                            ]
                        )
                    ]
                )
            ]
        )

        let payload = try decodeAlfred(AlfredRenderer.buildJSON(query: "make", entries: [entry]))

        #expect(payload.response.contains("\n◆ make up\ninvent\n- He made it up.\n"))
        #expect(!payload.response.contains("\n  ◆ make up"))
        #expect(!payload.response.contains("\n    invent"))
    }

    @Test func rendererPrefixesPhrasalVerbSenseDefinitionsWithExplicitForms() throws {
        let entry = DictionaryEntry(
            word: "make",
            dictionaryName: "Fixture",
            blocks: [
                ExtractedBlock(
                    kind: "phrase",
                    fields: ["text": ["make up"]],
                    blocks: [
                        ExtractedBlock(kind: "sense", fields: ["pos": ["intransitive verb"], "definition": ["化妆"]]),
                        ExtractedBlock(
                            kind: "sense",
                            fields: ["pos": ["reflexive verb"], "form": ["to make oneself up"], "definition": ["化妆"]]
                        )
                    ]
                )
            ]
        )

        let payload = try decodeAlfred(AlfredRenderer.buildJSON(query: "make", entries: [entry]))

        #expect(payload.response.contains("\n1. make up\n"))
        #expect(payload.response.contains("\n- 化妆\n"))
        #expect(payload.response.contains("\n- to make oneself up: 化妆\n"))
        #expect(payload.response.contains("\n*intransitive verb*\n- 化妆\n"))
        #expect(payload.response.contains("\n*reflexive verb*\n- to make oneself up: 化妆\n"))
        #expect(!payload.response.contains("\n**make up**\n"))
    }

    @Test func rendererDoesNotApplyPhraseHeadingPosToUntaggedSenses() throws {
        let entry = DictionaryEntry(
            word: "make",
            dictionaryName: "Fixture",
            blocks: [
                ExtractedBlock(
                    kind: "phrase",
                    fields: ["text": ["make do"]],
                    blocks: [
                        ExtractedBlock(kind: "sense", fields: ["definition": ["manage with less"]]),
                        ExtractedBlock(kind: "sense", fields: ["pos": ["verb"], "definition": ["cope"]])
                    ]
                )
            ]
        )

        let payload = try decodeAlfred(AlfredRenderer.buildJSON(query: "make", entries: [entry]))

        #expect(payload.response.contains("\n1. make do\n"))
        #expect(!payload.response.contains("**make do** · *verb*"))
        #expect(payload.response.contains("\n- manage with less\n*verb*\n- cope\n"))
    }

    @Test func rendererCompactsSpanishTopLevelPhrasesIntoNumberedList() throws {
        let entry = DictionaryEntry(
            word: "hablar",
            dictionaryName: "Español-Chino",
            blocks: [
                ExtractedBlock(
                    kind: "phrase",
                    fields: ["text": ["caha uno habla como quien es"]],
                    blocks: [
                        ExtractedBlock(kind: "sense", fields: ["definition": ["什么出身的人讲什么话"]])
                    ]
                ),
                ExtractedBlock(
                    kind: "phrase",
                    fields: ["text": ["dar que ~"]],
                    blocks: [
                        ExtractedBlock(
                            kind: "sense",
                            fields: ["definition": ["招人非议:"]],
                            blocks: [
                                ExtractedBlock(
                                    kind: "example",
                                    fields: [
                                        "text": ["Con su comportamiento extravagante ha dado mucho que ~."],
                                        "translation": ["他的荒唐行为招致许多非议。"]
                                    ]
                                )
                            ]
                        )
                    ]
                ),
                ExtractedBlock(
                    kind: "phrase",
                    fields: ["text": ["echar a ~"]],
                    blocks: [
                        ExtractedBlock(kind: "sense", fields: ["definition": ["⑴ (幼儿) 开口学话"]]),
                        ExtractedBlock(kind: "sense", fields: ["definition": ["⑵ 打破沉默, 突然开口"]])
                    ]
                )
            ]
        )

        let payload = try decodeAlfred(AlfredRenderer.buildJSON(query: "hablar", entries: [entry]))

        #expect(payload.response.contains("""
        #### Phrasal verbs

        1. caha uno habla como quien es 什么出身的人讲什么话

        2. dar que ~ 招人非议:
        - Con su comportamiento extravagante ha dado mucho que ~. 他的荒唐行为招致许多非议。

        3. echar a ~
        - ⑴ (幼儿) 开口学话
        - ⑵ 打破沉默, 突然开口
        """))
        #expect(!payload.response.contains("**dar que ~**"))
        #expect(!payload.response.contains("\n  - Con su comportamiento extravagante"))
    }
}

struct EntryDeduperTests {
    @Test func dedupeRemovesOnlyFullyIdenticalEntries() {
        let example = ExtractedBlock(kind: "example", fields: ["text": ["the Renaissance"]])
        let properNoun = ExtractedBlock(
            kind: "sense",
            fields: ["pos": ["proper noun"]],
            blocks: [example]
        )
        let noun = ExtractedBlock(kind: "sense", fields: ["pos": ["noun"], "definition": ["复兴"]])
        let entry = DictionaryEntry(
            word: "Renaissance",
            dictionaryName: "Oxford",
            fields: ["pronunciation": ["r", "r"]],
            blocks: [properNoun, noun]
        )

        let deduped = EntryDeduper().dedupe([entry, entry])

        #expect(deduped.count == 1)
        #expect(deduped.first?.fields["pronunciation"] == ["r", "r"])
        #expect(deduped.first?.blocks.count == 2)
        #expect(deduped.first?.blocks.first?.childBlocks(kind: "example").count == 1)
    }

    @Test func dedupePreservesSameHeadwordEntriesWithDifferentBlocksOrFieldsOrMatchKind() {
        let base = DictionaryEntry(
            word: "lead",
            dictionaryName: "Fixture",
            fields: ["pronunciation": ["led"]],
            blocks: [ExtractedBlock(kind: "sense", fields: ["definition": ["a metal"]])]
        )
        let differentBlock = DictionaryEntry(
            word: "lead",
            dictionaryName: "Fixture",
            fields: ["pronunciation": ["led"]],
            blocks: [ExtractedBlock(kind: "sense", fields: ["definition": ["to guide"]])]
        )
        let differentField = DictionaryEntry(
            word: "lead",
            dictionaryName: "Fixture",
            fields: ["pronunciation": ["leed"]],
            blocks: [ExtractedBlock(kind: "sense", fields: ["definition": ["a metal"]])]
        )
        let differentMatch = DictionaryEntry(
            word: "lead",
            dictionaryName: "Fixture",
            fields: ["pronunciation": ["led"]],
            blocks: [ExtractedBlock(kind: "sense", fields: ["definition": ["a metal"]])],
            matchKind: .prefix
        )
        let differentDictionary = DictionaryEntry(
            word: "lead",
            dictionaryName: "Other",
            fields: ["pronunciation": ["led"]],
            blocks: [ExtractedBlock(kind: "sense", fields: ["definition": ["a metal"]])]
        )
        let differentWord = DictionaryEntry(
            word: "leads",
            dictionaryName: "Fixture",
            fields: ["pronunciation": ["led"]],
            blocks: [ExtractedBlock(kind: "sense", fields: ["definition": ["a metal"]])]
        )

        let deduped = EntryDeduper().dedupe([
            base,
            differentBlock,
            differentField,
            differentMatch,
            differentDictionary,
            differentWord,
            base
        ])

        #expect(deduped.count == 6)
        #expect(deduped.map(\.word) == ["lead", "lead", "lead", "lead", "lead", "leads"])
        #expect(deduped.map(\.dictionaryName) == ["Fixture", "Fixture", "Fixture", "Fixture", "Other", "Fixture"])
    }
}

struct CommandSupportTests {
    @Test func normalModeStdoutIsJSONArrayAndStderrIsEmptyOnSuccess() throws {
        let result = LexicaCommandSupport.run(
            word: "run",
            customConfigPath: nil,
            alfred: false,
            executablePath: "/tmp/lexica",
            loadDefault: { _ in LexicaConfig(dictionaries: [:]) },
            search: { _, _ in
                [DictionaryEntry(word: "run", dictionaryName: "Fixture", blocks: [])]
            }
        )

        #expect(result.exitCode == 0)
        #expect(result.stderr == "")
        let entries = try JSONDecoder().decode([DictionaryEntry].self, from: Data(result.stdout.utf8))
        #expect(entries.first?.word == "run")
    }

    @Test func normalModeMissingConfigWritesOnlyStderrAndFails() {
        let result = LexicaCommandSupport.run(
            word: "run",
            customConfigPath: "/tmp/lexica-missing-\(UUID().uuidString).json",
            alfred: false,
            executablePath: "/tmp/lexica"
        )

        #expect(result.stdout == "")
        #expect(result.exitCode == 1)
        #expect(result.stderr.contains("Rules file not found"))
    }

    @Test func alfredModeMissingConfigWritesAlfredErrorJSONAndSucceeds() throws {
        let result = LexicaCommandSupport.run(
            word: "run",
            customConfigPath: "/tmp/lexica-missing-\(UUID().uuidString).json",
            alfred: true,
            executablePath: "/tmp/lexica"
        )

        #expect(result.stderr == "")
        #expect(result.exitCode == 0)
        let payload = try decodeAlfred(result.stdout)
        #expect(payload.response == "Could not load Lexica rules.")
        #expect(payload.footer.contains("Rules file not found"))
    }

    @Test func alfredModeSearchErrorIsNotRenderedAsNoResults() throws {
        let result = LexicaCommandSupport.run(
            word: "run",
            customConfigPath: nil,
            alfred: true,
            executablePath: "/tmp/LexicaAlfred",
            loadDefault: { _ in LexicaConfig(dictionaries: [:]) },
            search: { _, _ in throw LexicaEngineError.dictionaryServicesUnavailable }
        )

        let payload = try decodeAlfred(result.stdout)
        #expect(payload.response == "Could not look up \"run\".")
        #expect(payload.footer != "No dictionaries matched.")
    }
}

private struct AlfredPayload: Decodable {
    struct Behaviour: Decodable {
        let response: String
        let scroll: String
        let inputfield: String
    }

    let response: String
    let footer: String
    let behaviour: Behaviour
}

private func decodeAlfred(_ json: String) throws -> AlfredPayload {
    try JSONDecoder().decode(AlfredPayload.self, from: Data(json.utf8))
}

private func loadProjectConfig() throws -> LexicaConfig {
    try ConfigLoader.load(from: projectRoot().appendingPathComponent("config/rules.json"))
}

private func projectRoot() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
}
