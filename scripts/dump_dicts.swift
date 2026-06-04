#!/usr/bin/env swift
import Foundation
import CoreServices

// 引入 macOS 私有接口
@_silgen_name("DCSGetActiveDictionaries") func DCSGetActiveDictionaries() -> Unmanaged<CFArray>?
@_silgen_name("DCSDictionaryGetName") func DCSDictionaryGetName(_ dictionary: DCSDictionaryRef?) -> Unmanaged<CFString>?
@_silgen_name("DCSCopyRecordsForSearchString") func DCSCopyRecordsForSearchString(_ dictionary: DCSDictionaryRef?, _ string: CFString, _ method: Int, _ maxCount: Int) -> Unmanaged<CFArray>?
@_silgen_name("DCSRecordCopyData") func DCSRecordCopyData(_ record: DCSRecordRef?, _ outputStyle: Int) -> Unmanaged<CFString>?
typealias DCSDictionaryRef = CFTypeRef
typealias DCSRecordRef = CFTypeRef

let words = [
    "run", "apple", "take off", "serendipity", "better", "quickly", "however", "in", "data", "read",
    "correr", "agua", "darse cuenta", "bueno", "rápidamente", "fui", "sin embargo", "ojalá", "luz", "por"
]

struct DumpResult: Codable {
    let word: String
    let dictionary: String
    let rawHTML: String
}

var allResults: [DumpResult] = []
guard let activeDicts = DCSGetActiveDictionaries()?.takeUnretainedValue() as? [DCSDictionaryRef] else {
    print("Failed to get active dictionaries.")
    exit(1)
}

print("Starting to fetch dictionary data...")

for word in words {
    for dict in activeDicts {
        let dictName = (DCSDictionaryGetName(dict)?.takeUnretainedValue() as String?) ?? "Unknown"
        
        guard let records = DCSCopyRecordsForSearchString(dict, word as CFString, 0, 5)?.takeRetainedValue() as? [DCSRecordRef] else { continue }
        
        for record in records {
            // outputStyle: 0 代表原生 HTML 结构
            if let html = DCSRecordCopyData(record, 0)?.takeRetainedValue() as String? {
                allResults.append(DumpResult(word: word, dictionary: dictName, rawHTML: html))
            }
        }
    }
}

// 动态解析绝对路径，对齐目录结构：项目根目录/data/dict_dump.json
let scriptURL = URL(fileURLWithPath: #file)
let projectRootURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let dataDirURL = projectRootURL.appendingPathComponent("data")

do {
    // 自动创建 data 目录（如果不存在）
    try FileManager.default.createDirectory(at: dataDirURL, withIntermediateDirectories: true, attributes: nil)
    
    let fileURL = dataDirURL.appendingPathComponent("dict_dump.json")
    
    let encoder = JSONEncoder()
    encoder.outputFormatting = .prettyPrinted
    let jsonData = try encoder.encode(allResults)
    if let jsonString = String(data: jsonData, encoding: .utf8) {
        try jsonString.write(to: fileURL, atomically: true, encoding: .utf8)
        print("✅ Successfully dumped \(allResults.count) records.")
        print("📁 Saved to: \(fileURL.path)")
    }
} catch {
    print("❌ Failed to save data: \(error)")
}