import Foundation
import SwiftSoup

struct EntryParser {
    func parse(
        html: String,
        word: String,
        dictionaryName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        let document = try SwiftSoup.parse(html)

        switch rule.parseMode ?? .css {
        case .css:
            return try parseByCSSSelector(document: document, word: word, dictionaryName: dictionaryName, rule: rule)
        case .sequential:
            return try parseBySequentialScan(document: document, word: word, dictionaryName: dictionaryName, rule: rule)
        }
    }

    private func parseByCSSSelector(
        document: Document,
        word: String,
        dictionaryName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        guard let cssRule = rule.css else { return nil }

        var senses: [Sense] = []
        let globalPos = try? document.select(cssRule.posSelector).first()?.text()

        var senseElements = try document.select(cssRule.senseContainer)
        if senseElements.isEmpty(), let fallback = cssRule.fallbackSenseContainer {
            senseElements = try document.select(fallback)
        }

        for element in senseElements {
            let localPos = try? element.select(cssRule.posSelector).first()?.text()
            let finalPos = (localPos?.isEmpty == false) ? localPos : globalPos

            let cloneDocument = try SwiftSoup.parseBodyFragment(element.outerHtml())
            guard let cloneBody = cloneDocument.body() else { continue }

            if let exampleContainer = cssRule.exampleContainer, !exampleContainer.isEmpty {
                try cloneBody.select(exampleContainer).remove()
            }
            try cloneBody.select(".sn, .gp").remove()
            if let nodesToRemove = cssRule.nodesToRemove, !nodesToRemove.isEmpty {
                try cloneBody.select(nodesToRemove).remove()
            }

            var definition = try cloneBody.select(cssRule.definitionSelector).text()
            if definition.isEmpty {
                definition = try cloneBody.text()
            }
            definition = clean(definition)

            if definition.isEmpty || definition == finalPos { continue }

            let examples = try parseExamples(in: element, rule: cssRule)
            senses.append(Sense(
                pos: finalPos?.isEmpty == false ? finalPos : nil,
                definition: definition,
                examples: examples
            ))
        }

        let conjugations = try parseConjugations(from: document, rule: rule)
        guard !senses.isEmpty || conjugations != nil else { return nil }

        let headword = extractHeadword(from: document, rule: rule) ?? word
        return DictionaryEntry(
            word: headword,
            dictionaryName: dictionaryName,
            senses: senses,
            conjugations: conjugations
        )
    }

    private func parseBySequentialScan(
        document: Document,
        word: String,
        dictionaryName: String,
        rule: ExtractionRule
    ) throws -> DictionaryEntry? {
        guard let sequentialRule = rule.sequential else { return nil }

        var senses: [Sense] = []
        var currentPos: String?
        var currentDefinition: String?
        var currentExamples: [Example] = []

        func flushSense() {
            guard let definition = currentDefinition else { return }
            let cleanDefinition = clean(definition)
            guard !cleanDefinition.isEmpty, cleanDefinition != currentPos else { return }

            senses.append(Sense(pos: currentPos, definition: cleanDefinition, examples: currentExamples))
            currentDefinition = nil
            currentExamples = []
        }

        let rootSelector = sequentialRule.rootSelector ?? "content"
        let contentRoot: Element
        if let root = try document.select(rootSelector).first() {
            contentRoot = root
        } else if let body = document.body() {
            contentRoot = body
        } else {
            return nil
        }

        let children: [Element]
        if sequentialRule.scanDirectChildrenOnly ?? true {
            children = contentRoot.children().array()
        } else {
            children = try contentRoot.select("*").array()
        }

        for child in children {
            if elementMatches(child, sequentialRule.posNodeSelector) {
                flushSense()
                let posText = try clean(child.text())
                currentPos = posText.isEmpty ? nil : posText
                continue
            }

            if elementMatches(child, sequentialRule.definitionNodeSelector) {
                flushSense()
                let cloneDocument = try SwiftSoup.parseBodyFragment(child.outerHtml())
                if let cloneBody = cloneDocument.body() {
                    if let nodesToRemove = sequentialRule.definitionNodesToRemove, !nodesToRemove.isEmpty {
                        try cloneBody.select(nodesToRemove).remove()
                    }
                    currentDefinition = try clean(cloneBody.text())
                }
                continue
            }

            if let exampleSelector = sequentialRule.exampleNodeSelector, elementMatches(child, exampleSelector) {
                let source = try child.select(sequentialRule.exampleSourceSelector ?? "").text()
                let translation = try child.select(sequentialRule.exampleTargetSelector ?? "").text()
                let cleanSource = clean(source)
                let cleanTranslation = clean(translation)

                if !cleanSource.isEmpty {
                    currentExamples.append(Example(
                        text: cleanSource,
                        translation: cleanTranslation.isEmpty ? nil : cleanTranslation
                    ))
                }
                continue
            }

            if let ignoreSelector = sequentialRule.ignoreNodeSelector, elementMatches(child, ignoreSelector) {
                continue
            }
        }

        flushSense()

        let conjugations = try parseConjugations(from: document, rule: rule)
        let headword = (try? document.select("d|entry").first()?.attr("d:title"))
            ?? extractHeadword(from: document, rule: rule)
            ?? word

        guard !senses.isEmpty || conjugations != nil else { return nil }
        return DictionaryEntry(
            word: headword,
            dictionaryName: dictionaryName,
            senses: senses,
            conjugations: conjugations
        )
    }

    private func parseExamples(in element: Element, rule: CSSRule) throws -> [Example] {
        guard let exampleContainer = rule.exampleContainer, !exampleContainer.isEmpty else {
            return []
        }

        return try element.select(exampleContainer).array().compactMap { exampleElement in
            let source = try? exampleElement.select(rule.exampleSourceSelector ?? "").text()
            let target = try? exampleElement.select(rule.exampleTargetSelector ?? "").text()
            guard let source = source.map(clean), !source.isEmpty else { return nil }
            let translation = target.map(clean).flatMap { $0.isEmpty ? nil : $0 }
            return Example(text: source, translation: translation)
        }
    }

    private func parseConjugations(from document: Document, rule: ExtractionRule) throws -> [String]? {
        guard let selector = rule.conjugationTableSelector else { return nil }

        let elements = try document.select(selector)
        guard !elements.isEmpty() else { return nil }
        return try elements.array().map { try clean($0.text()) }
    }

    private func extractHeadword(from document: Document, rule: ExtractionRule) -> String? {
        guard let selector = rule.headwordSelector, !selector.isEmpty else { return nil }
        return (try? document.select(selector).first()?.text()).map(clean)
    }

    private func elementMatches(_ element: Element, _ selector: String) -> Bool {
        let specialChars = CharacterSet(charactersIn: ".#[: >+~")
        if selector.rangeOfCharacter(from: specialChars) == nil {
            return element.tagName().lowercased() == selector
        }

        guard let parent = element.parent() else { return false }
        let matches = (try? parent.select(":scope > \(selector)").array()) ?? []
        return matches.contains(where: { $0 === element })
    }

    private func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
