import Foundation

// MARK: - 外置提取规则模型 (Configuration Driven)

public enum ParseMode: String, Codable {
    case css        // 默认：CSS 选择器模式（牛津、柯林斯）
    case sequential // 顺序扫描模式（西语词典平级兄弟节点结构）
}

public struct LexicaConfig: Codable {
    public let dictionaries: [String: ExtractionRule]
    public let fallback: ExtractionRule?
}

public struct ExtractionRule: Codable {
    public let parseMode: ParseMode?          // nil 时默认 .css
    public let senseContainer: String
    public let posSelector: String
    public let definitionSelector: String
    public let exampleContainer: String?
    public let exampleSourceSelector: String?
    public let exampleTargetSelector: String?
    public let conjugationTableSelector: String?
    public let nodesToRemove: String?
    public let fallbackSenseContainer: String?
    public let headwordSelector: String?
}
