import Foundation

public struct LexicaCommandResult {
    public let stdout: String
    public let stderr: String
    public let exitCode: Int32

    public init(stdout: String = "", stderr: String = "", exitCode: Int32 = 0) {
        self.stdout = stdout
        self.stderr = stderr
        self.exitCode = exitCode
    }
}

public enum LexicaCommandSupport {
    public typealias DefaultConfigLoader = (_ executablePath: String) throws -> LexicaConfig
    public typealias FileConfigLoader = (_ url: URL) throws -> LexicaConfig
    public typealias Searcher = (_ config: LexicaConfig, _ word: String) throws -> [DictionaryEntry]

    public static func run(
        word: String,
        customConfigPath: String?,
        alfred: Bool,
        executablePath: String,
        loadDefault: DefaultConfigLoader = { try ConfigLoader.loadDefault(executablePath: $0) },
        loadFrom: FileConfigLoader = { try ConfigLoader.load(from: $0) },
        search: Searcher = { config, word in try LexicaEngine(config: config).search(word: word) }
    ) -> LexicaCommandResult {
        let config: LexicaConfig
        do {
            config = try loadConfig(
                customConfigPath: customConfigPath,
                executablePath: executablePath,
                loadDefault: loadDefault,
                loadFrom: loadFrom
            )
        } catch {
            return errorResult(
                alfred: alfred,
                message: "Could not load Lexica rules.",
                footer: error.localizedDescription,
                stderr: error.localizedDescription
            )
        }

        if alfred, word.isEmpty {
            return LexicaCommandResult(stdout: AlfredRenderer.buildJSON(query: word, entries: entriesForEmptyQuery()) + "\n")
        }

        do {
            let entries = try search(config, word)
            if alfred {
                return LexicaCommandResult(stdout: AlfredRenderer.buildJSON(query: word, entries: entries) + "\n")
            }

            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
            let data = try encoder.encode(entries)
            let output = String(data: data, encoding: .utf8) ?? "[]"
            return LexicaCommandResult(stdout: output + "\n")
        } catch {
            return errorResult(
                alfred: alfred,
                message: "Could not look up \"\(word)\".",
                footer: error.localizedDescription,
                stderr: error.localizedDescription
            )
        }
    }

    private static func loadConfig(
        customConfigPath: String?,
        executablePath: String,
        loadDefault: DefaultConfigLoader,
        loadFrom: FileConfigLoader
    ) throws -> LexicaConfig {
        guard let customConfigPath else {
            return try loadDefault(executablePath)
        }

        let url = URL(fileURLWithPath: customConfigPath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw CommandSupportError.rulesFileNotFound(url)
        }
        return try loadFrom(url)
    }

    private static func errorResult(
        alfred: Bool,
        message: String,
        footer: String,
        stderr: String
    ) -> LexicaCommandResult {
        if alfred {
            return LexicaCommandResult(stdout: AlfredRenderer.buildErrorJSON(message: message, footer: footer) + "\n")
        }
        return LexicaCommandResult(stderr: stderr + "\n", exitCode: 1)
    }

    private static func entriesForEmptyQuery() -> [DictionaryEntry] {
        []
    }
}

private enum CommandSupportError: Error {
    case rulesFileNotFound(URL)
}

extension CommandSupportError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .rulesFileNotFound(let url):
            return "Rules file not found at: \(url.path)"
        }
    }
}
