import Foundation

public enum ParseMode: String, Codable {
    case container
    case sequential
}

public struct LexicaConfig: Codable {
    public let dictionaries: [String: ExtractionRule]
    public let fallback: ExtractionRule?

    public init(dictionaries: [String: ExtractionRule], fallback: ExtractionRule? = nil) {
        self.dictionaries = dictionaries
        self.fallback = fallback
    }

    public func merging(_ override: LexicaConfig) -> LexicaConfig {
        LexicaConfig(
            dictionaries: dictionaries.merging(override.dictionaries) { _, override in override },
            fallback: override.fallback ?? fallback
        )
    }
}

public struct ExtractionRule: Codable {
    public let mode: ParseMode
    public let headword: String?
    public let fields: [String: FieldRule]?
    public let blocks: [String: BlockRule]?
    public let sequential: SequentialRule?

    public init(
        mode: ParseMode,
        headword: String? = nil,
        fields: [String: FieldRule]? = nil,
        blocks: [String: BlockRule]? = nil,
        sequential: SequentialRule? = nil
    ) {
        self.mode = mode
        self.headword = headword
        self.fields = fields
        self.blocks = blocks
        self.sequential = sequential
    }

    enum CodingKeys: String, CodingKey {
        case mode
        case headword
        case fields
        case blocks
        case sequential
    }
}

public struct BlockRule: Codable {
    public let kind: String
    public let select: String
    public let remove: [String]?
    public let fields: [String: FieldRule]?
    public let blocks: [String: BlockRule]?

    public init(kind: String, select: String, remove: [String]? = nil, fields: [String: FieldRule]? = nil, blocks: [String: BlockRule]? = nil) {
        self.kind = kind
        self.select = select
        self.remove = remove
        self.fields = fields
        self.blocks = blocks
    }
}

public struct FieldRule: Codable {
    public let sources: [String]

    public init(sources: [String]) {
        self.sources = sources
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let source = try? container.decode(String.self) {
            self.sources = [source]
        } else {
            self.sources = try container.decode([String].self)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if sources.count == 1, let source = sources.first {
            try container.encode(source)
        } else {
            try container.encode(sources)
        }
    }
}

public struct SequentialRule: Codable {
    public let root: String?
    public let directChildrenOnly: Bool?
    public let pos: String
    public let definition: String
    public let example: String?
    public let exampleText: String?
    public let exampleTranslation: String?
    public let remove: [String]?
    public let ignore: String?
    public let phrase: String?
    public let phraseText: String?
    public let phraseDefinition: String?
    public let phraseExample: String?
    public let phraseExampleText: String?
    public let phraseExampleTranslation: String?

    public init(
        root: String? = nil,
        directChildrenOnly: Bool? = nil,
        pos: String,
        definition: String,
        example: String? = nil,
        exampleText: String? = nil,
        exampleTranslation: String? = nil,
        remove: [String]? = nil,
        ignore: String? = nil,
        phrase: String? = nil,
        phraseText: String? = nil,
        phraseDefinition: String? = nil,
        phraseExample: String? = nil,
        phraseExampleText: String? = nil,
        phraseExampleTranslation: String? = nil
    ) {
        self.root = root
        self.directChildrenOnly = directChildrenOnly
        self.pos = pos
        self.definition = definition
        self.example = example
        self.exampleText = exampleText
        self.exampleTranslation = exampleTranslation
        self.remove = remove
        self.ignore = ignore
        self.phrase = phrase
        self.phraseText = phraseText
        self.phraseDefinition = phraseDefinition
        self.phraseExample = phraseExample
        self.phraseExampleText = phraseExampleText
        self.phraseExampleTranslation = phraseExampleTranslation
    }
}
