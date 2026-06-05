import Foundation

public enum ParseMode: String, Codable {
    case css
    case sequential
}

public struct LexicaConfig: Codable {
    public let dictionaries: [String: ExtractionRule]
    public let fallback: ExtractionRule?
}

public struct ExtractionRule: Codable {
    public let parseMode: ParseMode?
    public let headwordSelector: String?
    public let conjugationTableSelector: String?
    public let css: CSSRule?
    public let sequential: SequentialRule?
}

public struct CSSRule: Codable {
    public let senseContainer: String
    public let posSelector: String
    public let definitionSelector: String
    public let exampleContainer: String?
    public let exampleSourceSelector: String?
    public let exampleTargetSelector: String?
    public let nodesToRemove: String?
    public let fallbackSenseContainer: String?
}

public struct SequentialRule: Codable {
    public let rootSelector: String?
    public let scanDirectChildrenOnly: Bool?
    public let posNodeSelector: String
    public let definitionNodeSelector: String
    public let exampleNodeSelector: String?
    public let exampleSourceSelector: String?
    public let exampleTargetSelector: String?
    public let definitionNodesToRemove: String?
    public let ignoreNodeSelector: String?
}