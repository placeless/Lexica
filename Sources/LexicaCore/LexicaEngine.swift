import Foundation
import CoreServices

// macOS 私有字典接口声明
@_silgen_name("DCSGetActiveDictionaries") func DCSGetActiveDictionaries() -> Unmanaged<CFArray>?
@_silgen_name("DCSDictionaryGetName") func DCSDictionaryGetName(_ dictionary: CFTypeRef?) -> Unmanaged<CFString>?
@_silgen_name("DCSCopyRecordsForSearchString") func DCSCopyRecordsForSearchString(_ dictionary: CFTypeRef?, _ string: CFString, _ method: Int, _ maxCount: Int) -> Unmanaged<CFArray>?
@_silgen_name("DCSRecordCopyData") func DCSRecordCopyData(_ record: CFTypeRef?, _ outputStyle: Int) -> Unmanaged<CFString>?

public class LexicaEngine {
    private let config: LexicaConfig
    private let options: SearchOptions
    private let parser = EntryParser()
    private let merger = EntryMerger()

    public init(config: LexicaConfig, options: SearchOptions = SearchOptions()) {
        self.config = config
        self.options = options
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
            if let exactRecords = DCSCopyRecordsForSearchString(dict, word as CFString, 0, options.exactMatchLimit)?
                .takeRetainedValue() as? [CFTypeRef], !exactRecords.isEmpty {
                records = exactRecords
                matchKind = .exact
            } else if let prefixRecords = DCSCopyRecordsForSearchString(dict, word as CFString, 1, options.prefixMatchLimit)?
                .takeRetainedValue() as? [CFTypeRef] {
                records = prefixRecords
                matchKind = .prefix
            }

            guard !records.isEmpty else { continue }

            for record in records {
                if let rawHTML = DCSRecordCopyData(record, 0)?.takeRetainedValue() as String? {
                    if let entry = try parser.parse(html: rawHTML, word: word, dictionaryName: dictName, rule: rule) {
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

        return merger.merge(results)
    }
}
