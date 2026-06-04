import Foundation

// MARK: - 词典通用领域模型 (Domain Model)

public enum MatchKind: String, Codable {
    case exact, prefix
}

public struct DictionaryEntry: Codable {
    public let word: String
    public let dictionaryName: String
    public let senses: [Sense]
    public let conjugations: [String]?
    public let matchKind: MatchKind

    public init(word: String, dictionaryName: String, senses: [Sense], conjugations: [String]? = nil, matchKind: MatchKind = .exact) {
        self.word = word
        self.dictionaryName = dictionaryName
        self.senses = senses
        self.conjugations = conjugations
        self.matchKind = matchKind
    }
}

public struct Sense: Codable {
    public let pos: String?
    public let definition: String
    public let examples: [Example]
    
    public init(pos: String?, definition: String, examples: [Example]) {
        self.pos = pos
        self.definition = definition
        self.examples = examples
    }
}

public struct Example: Codable {
    public let text: String
    public let translation: String?
    
    public init(text: String, translation: String?) {
        self.text = text
        self.translation = translation
    }
}