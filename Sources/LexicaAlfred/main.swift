import Foundation
import LexicaCore

let query = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : ""

func loadConfig() -> LexicaConfig? {
    // 1. User config override (for development)
    let userURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/lexica/rules.json")
    if let data = try? Data(contentsOf: userURL),
       let config = try? JSONDecoder().decode(LexicaConfig.self, from: data) {
        return config
    }

    // 2. Alongside the binary in an Alfred workflow
    let workflowURL = URL(
        fileURLWithPath: FileManager.default.currentDirectoryPath
    ).appendingPathComponent("rules.json")
    if let data = try? Data(contentsOf: workflowURL),
       let config = try? JSONDecoder().decode(LexicaConfig.self, from: data) {
        return config
    }

    return nil
}

guard let config = loadConfig() else {
    print(AlfredRenderer.buildJSON(query: query, entries: []))
    exit(0)
}

let engine = LexicaEngine(config: config)
let entries = (try? engine.search(word: query)) ?? []
print(AlfredRenderer.buildJSON(query: query, entries: entries))
