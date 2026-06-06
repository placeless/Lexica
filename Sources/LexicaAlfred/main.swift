import Foundation
import LexicaCore

let query = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : ""

let config: LexicaConfig
do {
    config = try ConfigLoader.loadDefault(executablePath: CommandLine.arguments[0])
} catch {
    print(AlfredRenderer.buildErrorJSON(message: "Could not load Lexica rules.", footer: "\(error.localizedDescription)"))
    exit(0)
}

let engine = LexicaEngine(config: config)
let entries = (try? engine.search(word: query)) ?? []
print(AlfredRenderer.buildJSON(query: query, entries: entries))
