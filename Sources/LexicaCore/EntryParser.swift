import Foundation
import SwiftSoup

public struct EntryParser {
    public init() {}

    public func parse(
        html: String,
        word: String,
        dictionaryName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        let document = try SwiftSoup.parse(html)

        switch rule.mode {
        case .container:
            return try parseContainer(document: document, word: word, dictionaryName: dictionaryName, rule: rule)
        case .sequential:
            return try parseSequential(document: document, word: word, dictionaryName: dictionaryName, rule: rule)
        }
    }

    private func parseContainer(
        document: Document,
        word: String,
        dictionaryName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        let fields = try extractFields(rule.fields, context: FieldContext(document: document, element: nil, cleanedElement: nil))
        let blocks = try parseBlocks(rule.blocks, in: document)
        guard !fields.isEmpty || !blocks.isEmpty else { return nil }

        let headword = try extractHeadword(from: document, rule: rule) ?? word
        return DictionaryEntry(word: headword, dictionaryName: dictionaryName, fields: fields, blocks: blocks)
    }

    private func parseSequential(
        document: Document,
        word: String,
        dictionaryName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        guard let sequentialRule = rule.sequential else { return nil }

        let fields = try extractFields(rule.fields, context: FieldContext(document: document, element: nil, cleanedElement: nil))
        var blocks: [ExtractedBlock] = []
        var currentPos: String?
        var currentDefinition: String?
        var currentExamples: [ExtractedBlock] = []

        func flushSense() {
            guard let definition = currentDefinition.map(clean), !definition.isEmpty else { return }
            guard definition != currentPos else { return }

            var senseFields: [String: [String]] = ["definition": [definition]]
            if let currentPos, !currentPos.isEmpty {
                senseFields["pos"] = [currentPos]
            }

            blocks.append(ExtractedBlock(kind: "sense", fields: senseFields, blocks: currentExamples))
            currentDefinition = nil
            currentExamples = []
        }

        let rootSelector = sequentialRule.root ?? "content"
        let contentRoot: Element
        if let root = try document.select(rootSelector).first() {
            contentRoot = root
        } else if let body = document.body() {
            contentRoot = body
        } else {
            return nil
        }

        let children = try scanElements(in: contentRoot, directChildrenOnly: sequentialRule.directChildrenOnly ?? true)

        for child in children {
            if elementMatches(child, sequentialRule.pos) {
                flushSense()
                let posText = try clean(child.text())
                currentPos = posText.isEmpty ? nil : posText
                continue
            }

            if elementMatches(child, sequentialRule.definition) {
                flushSense()
                let cleaned = try cleanedClone(of: child, removing: sequentialRule.remove ?? [])
                currentDefinition = try clean(cleaned.text())
                continue
            }

            if let exampleSelector = sequentialRule.example, elementMatches(child, exampleSelector) {
                let source = try child.select(sequentialRule.exampleText ?? "").text()
                let translation = try child.select(sequentialRule.exampleTranslation ?? "").text()
                let cleanSource = clean(source)
                let cleanTranslation = clean(translation)

                if !cleanSource.isEmpty {
                    var exampleFields = ["text": [cleanSource]]
                    if !cleanTranslation.isEmpty {
                        exampleFields["translation"] = [cleanTranslation]
                    }
                    currentExamples.append(ExtractedBlock(kind: "example", fields: exampleFields))
                }
                continue
            }

            if let ignoreSelector = sequentialRule.ignore, elementMatches(child, ignoreSelector) {
                continue
            }
        }

        flushSense()
        blocks += try parseSequentialPhrases(in: contentRoot, rule: sequentialRule)

        guard !fields.isEmpty || !blocks.isEmpty else { return nil }
        let headword = try extractHeadword(from: document, rule: rule) ?? word
        return DictionaryEntry(word: headword, dictionaryName: dictionaryName, fields: fields, blocks: blocks)
    }

    private func parseBlocks(_ rules: [String: BlockRule]?, in document: Document) throws -> [ExtractedBlock] {
        try parseBlocks(rules, under: document, document: document)
    }

    private func parseBlocks(_ rules: [String: BlockRule]?, in element: Element, document: Document) throws -> [ExtractedBlock] {
        try parseBlocks(rules, under: element, document: document)
    }

    private func parseBlocks(_ rules: [String: BlockRule]?, under root: Element, document: Document) throws -> [ExtractedBlock] {
        guard let rules else { return [] }
        var blocks: [ExtractedBlock] = []

        for candidate in try ownedBlockCandidates(for: rules, under: root) {
            if let block = try parseBlock(candidate.rule, element: candidate.element, document: document) {
                blocks.append(block)
            }
        }

        return blocks
    }

    private func parseBlock(_ rule: BlockRule, element: Element, document: Document) throws -> ExtractedBlock? {
        let childBlocks = try parseBlocks(rule.blocks, in: element, document: document)
        let cleaned = try cleanedClone(of: element, removing: cleanupSelectors(for: rule))
        let context = FieldContext(document: document, element: element, cleanedElement: cleaned)
        let fields = try extractFields(rule.fields, context: context)

        guard !fields.isEmpty || !childBlocks.isEmpty else { return nil }
        return ExtractedBlock(kind: rule.kind, fields: fields, blocks: childBlocks)
    }

    private func cleanupSelectors(for rule: BlockRule) -> [String] {
        var selectors = rule.remove ?? []
        selectors += (rule.blocks ?? [:]).values.map(\.select)
        return selectors
    }

    private func extractFields(_ rules: [String: FieldRule]?, context: FieldContext) throws -> [String: [String]] {
        guard let rules else { return [:] }

        var fields: [String: [String]] = [:]
        for (key, rule) in rules {
            let values = try extractField(rule, context: context)
            if !values.isEmpty {
                fields[key] = values
            }
        }
        return fields
    }

    private func extractField(_ rule: FieldRule, context: FieldContext) throws -> [String] {
        for expression in rule.sources {
            let source = try FieldSourceExpression(expression)
            let values = try extractValues(source, context: context)
            if !values.isEmpty {
                return values
            }
        }
        return []
    }

    private func extractValues(_ source: FieldSourceExpression, context: FieldContext) throws -> [String] {
        let elements: [Element]

        switch source.scope {
        case .selfNode:
            guard let element = context.cleanedElement ?? context.element else { return [] }
            elements = try selectIncludingSelf(source.selector, in: element)
        case .document:
            elements = try context.document.select(source.selector).array()
        case .closest:
            guard let element = context.element, let within = source.within else { return [] }
            guard let ancestor = closestAncestor(of: element, matching: within) else { return [] }
            elements = try selectIncludingSelf(source.selector, in: ancestor)
        case .previousSibling:
            guard let element = context.element else { return [] }
            elements = try previousSiblings(of: element).flatMap { try selectIncludingSelf(source.selector, in: $0) }
        }

        return try elements.map { try clean($0.text()) }.filter { !$0.isEmpty }.uniqued()
    }

    private func extractHeadword(from document: Document, rule: ExtractionRule) throws -> String? {
        guard let selector = rule.headword, !selector.isEmpty else { return nil }
        let text = try document.select(selector).first()?.text()
        return text.map(clean).flatMap { $0.isEmpty ? nil : $0 }
    }

    private func parseSequentialPhrases(in root: Element, rule: SequentialRule) throws -> [ExtractedBlock] {
        guard let phraseSelector = rule.phrase, !phraseSelector.isEmpty,
              let phraseTextSelector = rule.phraseText, !phraseTextSelector.isEmpty,
              let phraseDefinitionSelector = rule.phraseDefinition, !phraseDefinitionSelector.isEmpty else {
            return []
        }

        var phrases: [ExtractedBlock] = []
        for phraseElement in try root.select(phraseSelector).array() {
            let text = try clean(phraseElement.select(phraseTextSelector).first()?.text() ?? "")
            var fields: [String: [String]] = [:]
            if !text.isEmpty {
                fields["text"] = [text]
            }

            let senses = try parseSequentialPhraseSenses(in: phraseElement, rule: rule, definitionSelector: phraseDefinitionSelector)
            if !fields.isEmpty || !senses.isEmpty {
                phrases.append(ExtractedBlock(kind: "phrase", fields: fields, blocks: senses))
            }
        }
        return phrases
    }

    private func parseSequentialPhraseSenses(
        in phraseElement: Element,
        rule: SequentialRule,
        definitionSelector: String
    ) throws -> [ExtractedBlock] {
        var senses: [ExtractedBlock] = []
        var currentDefinition: String?
        var currentExamples: [ExtractedBlock] = []

        func flushSense() {
            guard let definition = currentDefinition.map(clean), !definition.isEmpty else { return }
            senses.append(ExtractedBlock(kind: "sense", fields: ["definition": [definition]], blocks: currentExamples))
            currentDefinition = nil
            currentExamples = []
        }

        for child in phraseElement.children().array() {
            if elementMatches(child, definitionSelector) {
                flushSense()
                let cleaned = try cleanedClone(of: child, removing: rule.remove ?? [])
                currentDefinition = try clean(cleaned.text())
                continue
            }

            if let exampleSelector = rule.phraseExample, elementMatches(child, exampleSelector),
               let example = try extractSequentialExample(
                from: child,
                textSelector: rule.phraseExampleText ?? rule.exampleText,
                translationSelector: rule.phraseExampleTranslation ?? rule.exampleTranslation
               ) {
                currentExamples.append(example)
            }
        }

        flushSense()
        return senses
    }

    private func extractSequentialExample(
        from element: Element,
        textSelector: String?,
        translationSelector: String?
    ) throws -> ExtractedBlock? {
        guard let textSelector, !textSelector.isEmpty else { return nil }
        let source = try element.select(textSelector).text()
        let translation = try translationSelector.map { try element.select($0).text() } ?? ""
        let cleanSource = clean(source)
        let cleanTranslation = clean(translation)

        guard !cleanSource.isEmpty else { return nil }
        var exampleFields = ["text": [cleanSource]]
        if !cleanTranslation.isEmpty {
            exampleFields["translation"] = [cleanTranslation]
        }
        return ExtractedBlock(kind: "example", fields: exampleFields)
    }

    private func ownedBlockCandidates(for rules: [String: BlockRule], under root: Element) throws -> [BlockCandidate] {
        let orderedRules = rules.keys.sorted().compactMap { key -> OrderedBlockRule? in
            guard let rule = rules[key] else { return nil }
            return OrderedBlockRule(index: orderedRulesIndex(for: key, in: rules), rule: rule)
        }
        var candidates: [BlockCandidate] = []

        for orderedRule in orderedRules {
            for element in try root.select(orderedRule.rule.select).array() {
                let candidate = BlockCandidate(rule: orderedRule.rule, element: element, ruleIndex: orderedRule.index)
                if isOwnedByCurrentLevel(candidate, root: root, siblingRules: orderedRules) {
                    candidates.append(candidate)
                }
            }
        }

        return deduplicated(candidates)
            .sorted { lhs, rhs in
                let lhsPath = domPath(lhs.element)
                let rhsPath = domPath(rhs.element)
                if lhsPath != rhsPath {
                    return lhsPath.lexicographicallyPrecedes(rhsPath)
                }
                return lhs.ruleIndex < rhs.ruleIndex
            }
    }

    private func orderedRulesIndex(for key: String, in rules: [String: BlockRule]) -> Int {
        rules.keys.sorted().firstIndex(of: key) ?? 0
    }

    private func isOwnedByCurrentLevel(
        _ candidate: BlockCandidate,
        root: Element,
        siblingRules: [OrderedBlockRule]
    ) -> Bool {
        var current = candidate.element.parent()
        while let ancestor = current, ancestor !== root {
            if siblingRules.contains(where: { elementMatches(ancestor, $0.rule.select) }) {
                return false
            }
            current = ancestor.parent()
        }
        return true
    }

    private func deduplicated(_ candidates: [BlockCandidate]) -> [BlockCandidate] {
        var unique: [BlockCandidate] = []
        for candidate in candidates {
            if !unique.contains(where: { $0.element === candidate.element }) {
                unique.append(candidate)
            }
        }
        return unique
    }

    private func domPath(_ element: Element) -> [Int] {
        var path: [Int] = []
        var current: Element? = element
        while let node = current {
            path.append(node.siblingIndex)
            current = node.parent()
        }
        return path.reversed()
    }

    private func cleanedClone(of element: Element, removing selectors: [String]) throws -> Element {
        let cloneDocument = try SwiftSoup.parseBodyFragment(element.outerHtml())
        guard let body = cloneDocument.body() else { return element }

        for selector in selectors where !selector.isEmpty {
            try body.select(selector).remove()
        }

        return body
    }

    private func scanElements(in element: Element, directChildrenOnly: Bool) throws -> [Element] {
        if directChildrenOnly {
            return element.children().array()
        }
        return try element.select("*").array()
    }

    private func elementMatches(_ element: Element, _ selector: String) -> Bool {
        if let simpleMatch = simpleSelectorMatch(element, selector) {
            return simpleMatch
        }

        let specialChars = CharacterSet(charactersIn: ".#[: >+~")
        if selector.rangeOfCharacter(from: specialChars) == nil {
            return element.tagName().lowercased() == selector
        }

        guard let parent = element.parent() else { return false }
        let descendantMatches = (try? parent.select(selector).array()) ?? []
        if descendantMatches.contains(where: { $0 === element }) {
            return true
        }

        let matches = (try? parent.select(":scope > \(selector)").array()) ?? []
        return matches.contains(where: { $0 === element })
    }

    private func closestAncestor(of element: Element, matching selector: String) -> Element? {
        var current = element.parent()
        while let candidate = current {
            if elementMatches(candidate, selector) {
                return candidate
            }
            current = candidate.parent()
        }
        return nil
    }

    private func simpleSelectorMatch(_ element: Element, _ selector: String) -> Bool? {
        let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.hasPrefix("."), trimmed.dropFirst().allSatisfy(isSimpleSelectorCharacter) {
            return element.hasClass(String(trimmed.dropFirst()))
        }

        if trimmed.hasPrefix("#"), trimmed.dropFirst().allSatisfy(isSimpleSelectorCharacter) {
            return ((try? element.attr("id")) ?? "") == String(trimmed.dropFirst())
        }

        if trimmed.allSatisfy(isSimpleSelectorCharacter) {
            return element.tagName().lowercased() == trimmed.lowercased()
        }

        return nil
    }

    private func isSimpleSelectorCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "-" || character == "_"
    }

    private func previousSiblings(of element: Element) -> [Element] {
        guard let parent = element.parent() else { return [] }
        var siblings: [Element] = []
        for child in parent.children().array() {
            if child === element { break }
            siblings.append(child)
        }
        return Array(siblings.reversed())
    }

    private func selectIncludingSelf(_ selector: String, in element: Element) throws -> [Element] {
        var elements = try element.select(selector).array()
        if elementMatches(element, selector), !elements.contains(where: { $0 === element }) {
            elements.insert(element, at: 0)
        }
        return elements
    }

    private func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct FieldContext {
    let document: Document
    let element: Element?
    let cleanedElement: Element?
}

private struct OrderedBlockRule {
    let index: Int
    let rule: BlockRule
}

private struct BlockCandidate {
    let rule: BlockRule
    let element: Element
    let ruleIndex: Int
}

private struct FieldSourceExpression {
    enum Scope {
        case selfNode
        case closest
        case previousSibling
        case document
    }

    let scope: Scope
    let within: String?
    let selector: String

    init(_ expression: String) throws {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.hasPrefix("closest(") {
            guard let closeParen = trimmed.firstIndex(of: ")") else {
                throw FieldSourceError.invalid(expression)
            }
            let start = trimmed.index(trimmed.startIndex, offsetBy: "closest(".count)
            let within = String(trimmed[start..<closeParen]).trimmingCharacters(in: .whitespacesAndNewlines)
            let selectorStart = trimmed.index(after: closeParen)
            let selector = String(trimmed[selectorStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !within.isEmpty, !selector.isEmpty else {
                throw FieldSourceError.invalid(expression)
            }
            self.scope = .closest
            self.within = within
            self.selector = selector
            return
        }

        let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2 else {
            throw FieldSourceError.invalid(expression)
        }

        switch parts[0] {
        case "self":
            self.scope = .selfNode
        case "previousSibling":
            self.scope = .previousSibling
        case "document":
            self.scope = .document
        default:
            throw FieldSourceError.invalid(expression)
        }

        self.within = nil
        self.selector = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
        if selector.isEmpty {
            throw FieldSourceError.invalid(expression)
        }
    }
}

private enum FieldSourceError: Error {
    case invalid(String)
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
