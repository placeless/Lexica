import Foundation

struct EntryDeduper {
    func dedupe(_ entries: [DictionaryEntry]) -> [DictionaryEntry] {
        var seen = Set<EntrySignature>()
        var deduped: [DictionaryEntry] = []

        for entry in entries {
            let signature = EntrySignature(entry)
            if seen.insert(signature).inserted {
                deduped.append(entry)
            }
        }

        return deduped
    }
}

private struct EntrySignature: Hashable {
    let word: String
    let dictionaryName: String
    let fields: [FieldSignature]
    let blocks: [BlockSignature]
    let matchKind: MatchKind

    init(_ entry: DictionaryEntry) {
        self.word = entry.word
        self.dictionaryName = entry.dictionaryName
        self.fields = FieldSignature.signatures(for: entry.fields)
        self.blocks = entry.blocks.map(BlockSignature.init)
        self.matchKind = entry.matchKind
    }
}

private struct BlockSignature: Hashable {
    let kind: String
    let fields: [FieldSignature]
    let blocks: [BlockSignature]

    init(_ block: ExtractedBlock) {
        self.kind = block.kind
        self.fields = FieldSignature.signatures(for: block.fields)
        self.blocks = block.blocks.map(BlockSignature.init)
    }
}

private struct FieldSignature: Hashable {
    let key: String
    let values: [String]

    static func signatures(for fields: [String: [String]]) -> [FieldSignature] {
        fields
            .keys
            .sorted()
            .map { FieldSignature(key: $0, values: fields[$0] ?? []) }
    }
}
