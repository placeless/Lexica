import Foundation

public struct AlfredRenderer {

    // MARK: - Codable 输出结构（让 JSONEncoder 处理所有转义）

    private struct AlfredResponse: Encodable {
        let response: String
        let footer: String
        let behaviour: Behaviour

        struct Behaviour: Encodable {
            let response: String
            let scroll: String
            let inputfield: String
        }
    }

    public static func buildJSON(query: String, entries: [DictionaryEntry]) -> String {
        let response: String
        let footer: String

        if query.isEmpty {
            response = "Type a word to look up."
            footer = "Lexica · macOS Dictionary"
        } else if entries.isEmpty {
            response = "No results for \"\(query)\"."
            footer = "No dictionaries matched."
        } else {
            response = renderText(query: query, entries: entries)
            footer = buildFooter(entries: entries)
            // footer = entries.count == 1
            //     ? "1 dictionary matched."
            //     : "\(entries.count) dictionaries matched."
        }

        let payload = AlfredResponse(
            response: response,
            footer: footer,
            behaviour: AlfredResponse.Behaviour(
                response: "append",
                scroll: "auto",
                inputfield: "clear"
            )
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(payload),
              let output = String(data: data, encoding: .utf8) else {
            return "{\"response\": \"Encoding error.\", \"footer\": \"\"}"
        }
        return output
    }

    public static func buildErrorJSON(message: String, footer: String = "Lexica configuration error") -> String {
        let payload = AlfredResponse(
            response: message,
            footer: footer,
            behaviour: AlfredResponse.Behaviour(
                response: "replace",
                scroll: "auto",
                inputfield: "clear"
            )
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(payload),
              let output = String(data: data, encoding: .utf8) else {
            return "{\"response\": \"Configuration error.\", \"footer\": \"Lexica\"}"
        }
        return output
    }

    // MARK: - 纯文本排版

    private static func renderText(query: String, entries: [DictionaryEntry]) -> String {
        var lines: [String] = []

        lines.append("🔍 \(query)")
        lines.append("")
        lines.append("---")

        let dictOrder = entries.map(\.dictionaryName).removingDuplicates()
        let grouped = Dictionary(grouping: entries, by: \.dictionaryName)

        for dictName in dictOrder {
            let dictEntries = grouped[dictName]!
            lines.append("")
            // lines.append("` ◦ \(dictName) ◦ `")
            lines.append("🗞️ **\(dictName)**")
            lines.append("")

            for group in groupContiguousEntriesByWord(dictEntries) {
                lines.append("### \(group.word)")
                lines.append("")

                for (index, entry) in group.entries.enumerated() {
                    let previousEntry = index > 0 ? group.entries[index - 1] : nil
                    if previousEntry?.hasRenderableContent == true, entry.hasRenderableContent {
                        lines.append("***")
                        lines.append("")
                    }
                    appendEntryBody(entry, to: &lines)
                }

                lines.append("---")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - 工具

    private struct PosGroup {
        let pos: String?
        var senses: [ExtractedBlock]
    }

    private struct HeadwordGroup {
        let word: String
        var entries: [DictionaryEntry]
    }

    private static func groupContiguousEntriesByWord(_ entries: [DictionaryEntry]) -> [HeadwordGroup] {
        var groups: [HeadwordGroup] = []

        for entry in entries {
            if let last = groups.last, last.word == entry.word {
                groups[groups.count - 1].entries.append(entry)
            } else {
                groups.append(HeadwordGroup(word: entry.word, entries: [entry]))
            }
        }

        return groups
    }

    private static func appendEntryBody(_ entry: DictionaryEntry, to lines: inout [String]) {
        let senses = entry.blocks.filter { $0.kind == "sense" }
        let posGroups = groupByPos(senses)

        for group in posGroups {
            if let pos = group.pos, !pos.isEmpty {
                lines.append("***\(pos)***")
                lines.append("")
            }

            for (i, sense) in group.senses.enumerated() {
                let bullet = "\(i + 1)."
                let definition = sense.firstValue(for: "definition") ?? sense.firstValue(for: "text")
                if let definition, !definition.isEmpty {
                    lines.append("\(bullet) \(definition)")
                }

                appendExamples(from: sense, to: &lines)
                appendPhrases(from: sense, to: &lines)
                lines.append("")
            }
        }

        appendTopLevelPhrases(from: entry, to: &lines)
    }

    private static func groupByPos(_ senses: [ExtractedBlock]) -> [PosGroup] {
        var groups: [PosGroup] = []
        for sense in senses {
            let pos = sense.firstValue(for: "pos")
            if let last = groups.last, last.pos == pos {
                groups[groups.count - 1].senses.append(sense)
            } else {
                groups.append(PosGroup(pos: pos, senses: [sense]))
            }
        }
        return groups
    }

    private static func appendExamples(from block: ExtractedBlock, to lines: inout [String]) {
        for example in block.childBlocks(kind: "example") {
            guard let text = example.firstValue(for: "text"), !text.isEmpty else { continue }

            var line = text
            if let translation = example.firstValue(for: "translation"), !translation.isEmpty {
                line += " " + translation
            }
            lines.append("- \(line)")
        }
    }

    private static func appendPhrases(from block: ExtractedBlock, to lines: inout [String]) {
        for phrase in block.childBlocks(kind: "phrase") {
            guard let text = phrase.firstValue(for: "text"), !text.isEmpty else { continue }

            lines.append("◆ \(text)")
            if let definition = phrase.firstValue(for: "definition"), !definition.isEmpty {
                lines.append(definition)
            }
            appendExamples(from: phrase, to: &lines)
        }
    }

    private static func appendTopLevelPhrases(from entry: DictionaryEntry, to lines: inout [String]) {
        let phrases = entry.blocks.filter { $0.kind == "phrase" }
        guard !phrases.isEmpty else { return }

        lines.append("#### Phrasal verbs")
        lines.append("")

        var visibleIndex = 1
        for phrase in phrases {
            guard let text = phrase.firstValue(for: "text"), !text.isEmpty else { continue }
            let firstPos = phraseHeadingPos(phrase)
            var heading = "\(visibleIndex). \(text)"
            visibleIndex += 1
            if let firstPos, !firstPos.isEmpty {
                heading += " · *\(firstPos)*"
            }

            if let definition = phrase.firstValue(for: "definition"), !definition.isEmpty {
                heading += " \(definition)"
                lines.append(heading)
                appendFlatExamples(from: phrase, to: &lines)
                appendPhraseSenses(from: phrase, to: &lines)
            } else if appendSingleInlinePhraseSense(from: phrase, heading: heading, to: &lines) {
                appendFlatExamples(from: phrase, to: &lines)
            } else {
                lines.append(heading)
                appendFlatExamples(from: phrase, to: &lines)
                appendPhraseSenses(from: phrase, to: &lines)
            }

            lines.append("")
        }
    }

    private static func appendSingleInlinePhraseSense(
        from phrase: ExtractedBlock,
        heading: String,
        to lines: inout [String]
    ) -> Bool {
        let senses = phrase.childBlocks(kind: "sense")
        guard senses.count == 1, let sense = senses.first else { return false }
        guard (sense.firstValue(for: "pos") ?? "").isEmpty else { return false }

        let examples = sense.childBlocks(kind: "example")
        let explicitDefinition = sense.firstValue(for: "definition") ?? sense.firstValue(for: "text")
        let promotedDefinition = explicitDefinition == nil
            ? examples.first.map(exampleLine)
            : nil
        let definition = phraseSenseDefinition(form: sense.firstValue(for: "form"), definition: explicitDefinition ?? promotedDefinition)
        guard let definition, !definition.isEmpty else { return false }

        lines.append("\(heading) \(definition)")
        let examplesToRender = promotedDefinition == nil
            ? examples
            : Array(examples.dropFirst())
        appendNestedExamples(examplesToRender, to: &lines)
        return true
    }

    private static func appendPhraseSenses(from phrase: ExtractedBlock, to lines: inout [String]) {
        let senses = phrase.childBlocks(kind: "sense")
        let shouldRenderPosGroups = phraseHeadingPos(phrase) == nil
        var previousPos: String?

        for sense in senses {
            let pos = sense.firstValue(for: "pos")
            if shouldRenderPosGroups, pos != previousPos {
                if let pos, !pos.isEmpty {
                    lines.append("*\(pos)*")
                }
            }
            previousPos = pos

            let examples = sense.childBlocks(kind: "example")
            let explicitDefinition = sense.firstValue(for: "definition") ?? sense.firstValue(for: "text")
            let promotedDefinition = explicitDefinition == nil
                ? examples.first.map(exampleLine)
                : nil
            let definition = phraseSenseDefinition(form: sense.firstValue(for: "form"), definition: explicitDefinition ?? promotedDefinition)
            let examplesToRender = promotedDefinition == nil
                ? examples
                : Array(examples.dropFirst())

            if let definition, !definition.isEmpty {
                lines.append("- \(definition)")
            }
            appendNestedExamples(examplesToRender, to: &lines)
        }
    }

    private static func phraseHeadingPos(_ phrase: ExtractedBlock) -> String? {
        let sensePos = phrase.childBlocks(kind: "sense").map { $0.firstValue(for: "pos") }
        guard !sensePos.isEmpty, sensePos.allSatisfy({ ($0 ?? "").isEmpty == false }) else {
            return nil
        }

        let distinctPos = sensePos.compactMap { $0 }.removingDuplicates()
        return distinctPos.count == 1 ? distinctPos.first : nil
    }

    private static func phraseSenseDefinition(form: String?, definition: String?) -> String? {
        guard let definition, !definition.isEmpty else { return form }
        guard let form, !form.isEmpty, form != definition else { return definition }
        return "\(form): \(definition)"
    }

    private static func appendFlatExamples(from block: ExtractedBlock, to lines: inout [String]) {
        for example in block.childBlocks(kind: "example") {
            lines.append("- \(exampleLine(example))")
        }
        if !block.childBlocks(kind: "example").isEmpty {
            lines.append("")
        }
    }

    private static func appendNestedExamples(_ examples: [ExtractedBlock], to lines: inout [String]) {
        for example in examples {
            lines.append("- \(exampleLine(example))")
        }
    }

    private static func exampleLine(_ example: ExtractedBlock) -> String {
        guard let text = example.firstValue(for: "text"), !text.isEmpty else { return "" }

        var line = text
        if let translation = example.firstValue(for: "translation"), !translation.isEmpty {
            line += " " + translation
        }
        return line
    }

    private static func buildFooter(entries: [DictionaryEntry]) -> String {
        let exactEntries  = entries.filter { $0.matchKind == .exact }
        let prefixEntries = entries.filter { $0.matchKind == .prefix }

        var parts: [String] = []
        if !exactEntries.isEmpty {
            parts.append("Found: \(exactEntries.count) exact matches")
        }
        if !prefixEntries.isEmpty {
            parts.append("and \(prefixEntries.count) prefix matches")
        }
        return parts.joined(separator: " ")
    }
}

extension Array where Element: Equatable {
    func removingDuplicates() -> [Element] {
        var seen: [Element] = []
        return filter { seen.contains($0) ? false : (seen.append($0), true).1 }
    }
}

private extension DictionaryEntry {
    var hasRenderableContent: Bool {
        blocks.contains { block in
            switch block.kind {
            case "sense", "phrase":
                return !block.fields.isEmpty || !block.blocks.isEmpty
            default:
                return false
            }
        }
    }
}
