import Foundation

struct EntryMerger {
    func merge(_ entries: [DictionaryEntry]) -> [DictionaryEntry] {
        var merged: [String: DictionaryEntry] = [:]
        var order: [String] = []

        for entry in entries {
            let key = "\(entry.dictionaryName)__\(entry.word)"
            if let existing = merged[key] {
                merged[key] = DictionaryEntry(
                    word: existing.word,
                    dictionaryName: existing.dictionaryName,
                    fields: mergeFields(existing.fields, entry.fields),
                    blocks: existing.blocks + entry.blocks,
                    matchKind: existing.matchKind
                )
            } else {
                merged[key] = entry
                order.append(key)
            }
        }

        return order.compactMap { merged[$0] }
    }

    private func mergeFields(_ lhs: [String: [String]], _ rhs: [String: [String]]) -> [String: [String]] {
        var merged = lhs
        for (key, values) in rhs {
            merged[key] = (merged[key] ?? []) + values
        }
        return merged
    }
}
