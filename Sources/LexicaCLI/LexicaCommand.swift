import ArgumentParser
import Foundation
import LexicaCore

@main
struct LexicaCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "lexica",
        abstract: "A data-driven dictionary extraction tool."
    )

    @Argument(help: "The word to search for.")
    var word: String

    @Option(name: .shortAndLong, help: "Path to external rules.json. Overrides default ~/.config/lexica/rules.json")
    var config: String?

    @Flag(name: .long, help: "Output Alfred Text View JSON format.")
    var alfred: Bool = false

    mutating func run() throws {
        let lexicaConfig: LexicaConfig

        if let customConfig = config {
            let url = URL(fileURLWithPath: customConfig)
            guard FileManager.default.fileExists(atPath: url.path) else {
                print("❌ Rules file not found at: \(url.path)")
                throw ExitCode.failure
            }
            lexicaConfig = try ConfigLoader.load(from: url)
        } else {
            let projectConfig = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("config/rules.json")
            lexicaConfig = try ConfigLoader.loadDefault(additionalSearchURLs: [projectConfig])
        }

        if !alfred {
            print("✅ Successfully loaded rules.")
            print("🔍 Searching for: '\(word)'")
        }

        let engine = LexicaEngine(config: lexicaConfig)
        let entries = try engine.search(word: word)

        if alfred {
            print(AlfredRenderer.buildJSON(query: word, entries: entries))
        } else {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
            let data = try encoder.encode(entries)
            if let output = String(data: data, encoding: .utf8) {
                print(output)
            }
        }
    }
}
