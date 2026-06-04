#!/usr/bin/env swift
import Foundation
import CoreServices

@_silgen_name("DCSGetActiveDictionaries") func DCSGetActiveDictionaries() -> Unmanaged<CFArray>?
@_silgen_name("DCSDictionaryGetName") func DCSDictionaryGetName(_ dictionary: CFTypeRef?) -> Unmanaged<CFString>?
@_silgen_name("DCSCopyRecordsForSearchString") func DCSCopyRecordsForSearchString(_ dictionary: CFTypeRef?, _ string: CFString, _ method: Int, _ maxCount: Int) -> Unmanaged<CFArray>?
@_silgen_name("DCSRecordCopyData") func DCSRecordCopyData(_ record: CFTypeRef?, _ outputStyle: Int) -> Unmanaged<CFString>?
@_silgen_name("DCSRecordGetHeadword") func DCSRecordGetHeadword(_ record: CFTypeRef?) -> Unmanaged<CFString>?

// 如果传参就查单个词，否则批量查语料词汇
let testWords = CommandLine.arguments.count > 1
    ? Array(CommandLine.arguments.dropFirst())
    : ["run", "apple", "better", "however", "in",
       "correr", "agua", "bueno", "por", "ojalá"]

guard let activeDicts = DCSGetActiveDictionaries()?.takeUnretainedValue() as? [CFTypeRef] else {
    print("❌ Cannot access active dictionaries."); exit(1)
}

let scriptURL = URL(fileURLWithPath: #file)
let dataDir = scriptURL.deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("data/html_samples")

try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
print("📁 Output directory: \(dataDir.path)\n")

for word in testWords {
    print("🔎 [\(word)]")
    for dict in activeDicts {
        let dictName = (DCSDictionaryGetName(dict)?.takeUnretainedValue() as String?) ?? "Unknown"
        let records = DCSCopyRecordsForSearchString(dict, word as CFString, 0, 30)?
            .takeRetainedValue() as? [CFTypeRef] ?? []

        if records.isEmpty {
            print("  📕 \(dictName): 0 records")
            continue
        }

        // 只保存第一条（主词条）
        if let html = DCSRecordCopyData(records[0], 0)?.takeRetainedValue() as String? {
            let safeName = dictName
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: " ", with: "_")
            let fileName = "\(word)__\(safeName).html"
            let outURL = dataDir.appendingPathComponent(fileName)
            try? html.write(to: outURL, atomically: true, encoding: .utf8)
            print("  ✅ \(dictName): saved → \(fileName)")
        }
    }
}

print("\n✅ Done. Open files in browser or run analyze script.")