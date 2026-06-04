import Foundation
import LexicaCore

let query = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : ""

func loadConfig() throws -> LexicaConfig {
    // 1. Current directory — alongside the binary in an Alfred workflow
    let cwdURL = URL(
        fileURLWithPath: FileManager.default.currentDirectoryPath
    ).appendingPathComponent("rules.json")

    if FileManager.default.fileExists(atPath: cwdURL.path) {
        let data = try Data(contentsOf: cwdURL)
        return try JSONDecoder().decode(LexicaConfig.self, from: data)
    }

    // 2. Standard user config path and bundle fallback (for development)
    return try ConfigLoader.load()
}

let engine: LexicaEngine
do {
    let config = try loadConfig()
    engine = LexicaEngine(config: config)
} catch {
    print(AlfredRenderer.buildJSON(query: query, entries: []))
    exit(0)
}

let entries = (try? engine.search(word: query)) ?? []
print(AlfredRenderer.buildJSON(query: query, entries: entries))
