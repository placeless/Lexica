import Foundation
import LexicaCore

// Alfred Text View Script 模式：直接把 argv[1] 作为查询词
let query = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : ""

// 加载配置
let configURL = URL(fileURLWithPath: NSHomeDirectory())
    .appendingPathComponent(".config/lexica/rules.json")

guard FileManager.default.fileExists(atPath: configURL.path),
      let configData = try? Data(contentsOf: configURL),
      let lexicaConfig = try? JSONDecoder().decode(LexicaConfig.self, from: configData) else {
    print(AlfredRenderer.buildJSON(query: query, entries: []))
    exit(0)
}

let engine: LexicaEngine
do {
    let lexicaConfig = try ConfigLoader.load()
    engine = LexicaEngine(config: lexicaConfig)
} catch {
    print(AlfredRenderer.buildJSON(query: query, entries: []))
    exit(0)
}
let entries = (try? engine.search(word: query)) ?? []
print(AlfredRenderer.buildJSON(query: query, entries: entries))