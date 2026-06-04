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

            for entry in dictEntries {
                lines.append("### \(entry.word)")
                lines.append("")

                let posGroups = groupByPos(entry.senses)

                for group in posGroups {
                    if let pos = group.pos, !pos.isEmpty {
                        lines.append("***\(pos)***")
                        lines.append("")
                    }

                    for (i, sense) in group.senses.enumerated() {
                        let bullet = "\(i + 1)."
                        lines.append("\(bullet) \(sense.definition)")

                        for ex in sense.examples {
                            var exLine = ex.text
                            if let t = ex.translation, !t.isEmpty {
                                exLine += " " + t
                            }
                            lines.append("  - \(exLine)")
                        }
                        lines.append("")
                    }
                }

                lines.append("---")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - 工具

    private struct PosGroup {
        let pos: String?
        var senses: [Sense]
    }

    private static func groupByPos(_ senses: [Sense]) -> [PosGroup] {
        var groups: [PosGroup] = []
        for sense in senses {
            if let last = groups.last, last.pos == sense.pos {
                groups[groups.count - 1].senses.append(sense)
            } else {
                groups.append(PosGroup(pos: sense.pos, senses: [sense]))
            }
        }
        return groups
    }

    private static func circledNumber(_ n: Int) -> String {
        let circled = ["①","②","③","④","⑤","⑥","⑦","⑧","⑨","⑩"]
        return n <= circled.count ? circled[n - 1] : "\(n)."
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
        return parts.joined(separator: "  ·  ")
    }
}

extension Array where Element: Equatable {
    func removingDuplicates() -> [Element] {
        var seen: [Element] = []
        return filter { seen.contains($0) ? false : (seen.append($0), true).1 }
    }
}
