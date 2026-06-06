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
                    blocks: deduplicatedBlocks(existing.blocks + entry.blocks),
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
            merged[key] = ((merged[key] ?? []) + values).uniquedPreservingOrder()
        }
        return merged
    }

    private func deduplicatedBlocks(_ blocks: [ExtractedBlock]) -> [ExtractedBlock] {
        var seen = Set<BlockSignature>()
        var deduplicated: [ExtractedBlock] = []

        for block in blocks {
            let signature = BlockSignature(block)
            if seen.insert(signature).inserted {
                deduplicated.append(block)
            }
        }

        return deduplicated
    }
}

private struct BlockSignature: Hashable {
    let kind: String
    let fields: [FieldSignature]
    let blocks: [BlockSignature]

    init(_ block: ExtractedBlock) {
        self.kind = block.kind
        self.fields = block.fields
            .keys
            .sorted()
            .map { FieldSignature(key: $0, values: block.fields[$0] ?? []) }
        self.blocks = block.blocks.map(BlockSignature.init)
    }
}

private struct FieldSignature: Hashable {
    let key: String
    let values: [String]
}

private extension Array where Element: Hashable {
    func uniquedPreservingOrder() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
