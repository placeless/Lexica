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

    @Option(name: .shortAndLong, help: "Path to a full replacement rules.json file.")
    var config: String?

    @Flag(name: .long, help: "Output Alfred Text View JSON format.")
    var alfred: Bool = false

    mutating func run() throws {
        let result = LexicaCommandSupport.run(
            word: word,
            customConfigPath: config,
            alfred: alfred,
            executablePath: CommandLine.arguments[0]
        )

        write(result.stdout, to: .standardOutput)
        write(result.stderr, to: .standardError)

        if result.exitCode != 0 {
            throw ExitCode.failure
        }
    }

    private func write(_ text: String, to handle: FileHandle) {
        guard !text.isEmpty, let data = text.data(using: .utf8) else { return }
        handle.write(data)
    }
}
