import Foundation
import LexicaCore

let query = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : ""

let workflowConfig = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("rules.json")

guard let config = try? ConfigLoader.loadDefault(additionalSearchURLs: [workflowConfig]) else {
    print(AlfredRenderer.buildJSON(query: query, entries: []))
    exit(0)
}

let engine = LexicaEngine(config: config)
let entries = (try? engine.search(word: query)) ?? []
print(AlfredRenderer.buildJSON(query: query, entries: entries))
