import Foundation

public enum MatchKind: String, Codable {
    case exact, prefix
}

public struct DictionaryEntry: Codable {
    public let word: String
    public let dictionaryName: String
    public let fields: [String: [String]]
    public let blocks: [ExtractedBlock]
    public let matchKind: MatchKind

    public init(
        word: String,
        dictionaryName: String,
        fields: [String: [String]] = [:],
        blocks: [ExtractedBlock],
        matchKind: MatchKind = .exact
    ) {
        self.word = word
        self.dictionaryName = dictionaryName
        self.fields = fields
        self.blocks = blocks
        self.matchKind = matchKind
    }
}

public struct ExtractedBlock: Codable {
    public let kind: String
    public let fields: [String: [String]]
    public let blocks: [ExtractedBlock]

    public init(kind: String, fields: [String: [String]] = [:], blocks: [ExtractedBlock] = []) {
        self.kind = kind
        self.fields = fields
        self.blocks = blocks
    }
}

public extension ExtractedBlock {
    func values(for key: String) -> [String] {
        fields[key] ?? []
    }

    func firstValue(for key: String) -> String? {
        values(for: key).first
    }

    func childBlocks(kind: String) -> [ExtractedBlock] {
        blocks.filter { $0.kind == kind }
    }
}
