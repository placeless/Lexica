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
                    senses: existing.senses + entry.senses,
                    conjugations: existing.conjugations ?? entry.conjugations,
                    matchKind: existing.matchKind
                )
            } else {
                merged[key] = entry
                order.append(key)
            }
        }

        return order.compactMap { merged[$0] }
    }
}
