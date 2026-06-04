import Foundation
import CoreServices
import SwiftSoup

// macOS 私有字典接口声明
@_silgen_name("DCSGetActiveDictionaries") func DCSGetActiveDictionaries() -> Unmanaged<CFArray>?
@_silgen_name("DCSDictionaryGetName") func DCSDictionaryGetName(_ dictionary: CFTypeRef?) -> Unmanaged<CFString>?
@_silgen_name("DCSCopyRecordsForSearchString") func DCSCopyRecordsForSearchString(_ dictionary: CFTypeRef?, _ string: CFString, _ method: Int, _ maxCount: Int) -> Unmanaged<CFArray>?
@_silgen_name("DCSRecordCopyData") func DCSRecordCopyData(_ record: CFTypeRef?, _ outputStyle: Int) -> Unmanaged<CFString>?

public class LexicaEngine {
    private let config: LexicaConfig

    public init(config: LexicaConfig) {
        self.config = config
    }

    public func search(word: String) throws -> [DictionaryEntry] {
        var results: [DictionaryEntry] = []

        guard let activeDicts = DCSGetActiveDictionaries()?.takeUnretainedValue() as? [CFTypeRef] else {
            return results
        }

        for dict in activeDicts {
            let dictName = (DCSDictionaryGetName(dict)?.takeUnretainedValue() as String?) ?? "Unknown"

            guard let rule = config.dictionaries[dictName] ?? config.fallback else {
                continue
            }

            var records: [CFTypeRef] = []
            var matchKind: MatchKind = .exact
            if let exactRecords = DCSCopyRecordsForSearchString(dict, word as CFString, 0, 20)?
                .takeRetainedValue() as? [CFTypeRef], !exactRecords.isEmpty {
                records = exactRecords
                matchKind = .exact
            } else if let prefixRecords = DCSCopyRecordsForSearchString(dict, word as CFString, 1, 20)?
                .takeRetainedValue() as? [CFTypeRef] {
                records = prefixRecords
                matchKind = .prefix
            }

            guard !records.isEmpty else { continue }

            for record in records {
                if let rawHTML = DCSRecordCopyData(record, 0)?.takeRetainedValue() as String? {
                    if let entry = try parseHTML(html: rawHTML, word: word, dictName: dictName, rule: rule) {
                        results.append(DictionaryEntry(
                            word: entry.word,
                            dictionaryName: entry.dictionaryName,
                            senses: entry.senses,
                            conjugations: entry.conjugations,
                            matchKind: matchKind
                        ))
                    }
                }
            }
        }

        // 把同一词典名的多个 entry 合并（保持原始词典顺序）
        var merged: [String: DictionaryEntry] = [:]
        var order: [String] = []
        for entry in results {
            let key = "\(entry.dictionaryName)__\(entry.word)"
            if var existing = merged[key] {
                existing = DictionaryEntry(
                    word: existing.word,
                    dictionaryName: existing.dictionaryName,
                    senses: existing.senses + entry.senses,
                    conjugations: existing.conjugations ?? entry.conjugations,
                    matchKind: existing.matchKind
                )
                merged[key] = existing
            } else {
                merged[key] = entry
                order.append(key)
            }
        }

        return order.compactMap { merged[$0] }
    }

    // MARK: - 入口路由

    private func parseHTML(
        html: String,
        word: String,
        dictName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        let document = try SwiftSoup.parse(html)
        let mode = rule.parseMode ?? .css

        switch mode {
        case .css:
            return try parseByCSSSelector(document: document, word: word, dictName: dictName, rule: rule)
        case .sequential:
            return try parseBySequentialScan(document: document, word: word, dictName: dictName, rule: rule)
        }
    }

    // MARK: - CSS 选择器模式（牛津、柯林斯）

    private func parseByCSSSelector(
        document: Document,
        word: String,
        dictName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        var senses: [Sense] = []

        let globalPos = try? document.select(rule.posSelector).first()?.text()

        var senseElements = try document.select(rule.senseContainer)
        if senseElements.isEmpty(), let fallback = rule.fallbackSenseContainer {
            senseElements = try document.select(fallback)
        }

        for el in senseElements {
            let localPos = try? el.select(rule.posSelector).first()?.text()
            let finalPos = (localPos?.isEmpty == false) ? localPos : globalPos

            // Clone & Remove 模式
            let cloneHTML = try el.outerHtml()
            let cloneDoc = try SwiftSoup.parseBodyFragment(cloneHTML)
            guard let cloneEl = cloneDoc.body() else { continue }

            if let exContainerStr = rule.exampleContainer, !exContainerStr.isEmpty {
                try cloneEl.select(exContainerStr).remove()
            }
            try cloneEl.select(".sn, .gp").remove()
            if let removeStr = rule.nodesToRemove, !removeStr.isEmpty {
                try cloneEl.select(removeStr).remove()
            }

            var definition = try cloneEl.select(rule.definitionSelector).text()
            if definition.isEmpty {
                definition = try cloneEl.text()
            }
            definition = definition.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)

            if definition.isEmpty || definition == finalPos { continue }

            var examples: [Example] = []
            if let exContainerStr = rule.exampleContainer, !exContainerStr.isEmpty {
                let exampleElements = try el.select(exContainerStr)
                for exEl in exampleElements {
                    let source = try? exEl.select(rule.exampleSourceSelector ?? "").text()
                    let target = try? exEl.select(rule.exampleTargetSelector ?? "").text()
                    if let s = source, !s.isEmpty {
                        examples.append(Example(text: s, translation: target?.isEmpty == false ? target : nil))
                    }
                }
            }

            senses.append(Sense(
                pos: finalPos?.isEmpty == false ? finalPos : nil,
                definition: definition,
                examples: examples
            ))
        }

        var conjugations: [String]? = nil
        if let conjSelector = rule.conjugationTableSelector {
            let conjElements = try document.select(conjSelector)
            if !conjElements.isEmpty() {
                conjugations = try conjElements.array().map { try $0.text() }
            }
        }

        guard !senses.isEmpty || conjugations != nil else { return nil }
        let headword = extractHeadword(from: document, rule: rule) ?? word
        return DictionaryEntry(word: headword, dictionaryName: dictName, senses: senses, conjugations: conjugations)
    }

    // MARK: - 顺序扫描模式（西语词典平级兄弟节点结构）

    private func parseBySequentialScan(
        document: Document,
        word: String,
        dictName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        var senses: [Sense] = []

        // 顺序扫描状态机
        var currentPos: String? = nil
        var currentDef: String? = nil
        var currentExamples: [Example] = []

        // 把已积累的状态 flush 成一个 Sense
        func flushSense() {
            guard let def = currentDef,
                  !def.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty else { return }
            let cleanDef = def.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
            // 过滤掉仅由词性组成的空壳
            guard cleanDef != currentPos else { return }
            senses.append(Sense(pos: currentPos, definition: cleanDef, examples: currentExamples))
            currentDef = nil
            currentExamples = []
        }

        // 西语词典的内容根节点是 <content>，若无则回退到 body
        let contentRoot: Element
        if let content = try document.select("content").first() {
            contentRoot = content
        } else if let body = document.body() {
            contentRoot = body
        } else {
            return nil
        }

        // 扫描 content 的直接子节点（不递归，保持平级语义）
        for child in contentRoot.children().array() {
            let tag = child.tagName().lowercased()

            switch tag {
            case "type":
                // 新词性到来：先把上一个义项 flush
                flushSense()
                let posText = try child.text().trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                currentPos = posText.isEmpty ? nil : posText

            case "exp":
                // 新义项到来：先把上一个义项 flush
                flushSense()
                // 从 exp 里剔除 <loc>（地域标注）的文本但保留其余内容
                // 做法：clone 后去掉 loc 标签，取剩余文本
                let expCloneHTML = try child.outerHtml()
                let expCloneDoc = try SwiftSoup.parseBodyFragment(expCloneHTML)
                if let expBody = expCloneDoc.body() {
                    // loc 标注（如 "Amér."）保留：通常是有意义的语域信息
                    // 如需去除，取消下一行注释：
                    // try expBody.select("loc").remove()
                    currentDef = try expBody.text()
                        .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                }

            case "sample":
                // 例句挂载到当前 currentDef（不需要 flush）
                let sl = try child.select("sl").text()
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                let cn = try child.select("cn").text()
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                if !sl.isEmpty {
                    currentExamples.append(Example(
                        text: sl,
                        translation: cn.isEmpty ? nil : cn
                    ))
                }

            default:
                // div.container（带 nav-links 的导航块）等噪音节点直接忽略
                break
            }
        }

        // 扫描结束，flush 最后一个未提交的义项
        flushSense()

        // 变位表单独提取（sequential 模式同样支持）
        var conjugations: [String]? = nil
        if let conjSelector = rule.conjugationTableSelector {
            let conjElements = try document.select(conjSelector)
            if !conjElements.isEmpty() {
                conjugations = try conjElements.array().map { try $0.text() }
            }
        }

        let headword = (try? document.select("d|entry").first()?.attr("d:title"))
            ?? (try? document.select("hw").first()?.text().trimmingCharacters(in: .whitespacesAndNewlines))
            ?? word

        guard !senses.isEmpty || conjugations != nil else { return nil }
        return DictionaryEntry(word: headword, dictionaryName: dictName, senses: senses, conjugations: conjugations)
    }

    private func extractHeadword(from document: Document, rule: ExtractionRule) -> String? {
        guard let selector = rule.headwordSelector, !selector.isEmpty else { return nil }
        return try? document.select(selector).first()?.text()
    }
}
