import Foundation

public enum ConfigError: Error {
    case notFound
    case oldSchema(URL)
    case decodeFailed(URL, Error)
}

extension ConfigError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notFound:
            return "No rules.json file found."
        case .oldSchema(let url):
            return "Rules file uses the old css schema and must be migrated to the generic container/sequential schema: \(url.path)"
        case .decodeFailed(let url, let error):
            return "Could not decode rules file at \(url.path): \(error)"
        }
    }
}

public struct ConfigLoader {
    public static var userConfigURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/lexica/rules.json")
    }

    public static func load() throws -> LexicaConfig {
        try loadDefault()
    }

    public static func load(from url: URL) throws -> LexicaConfig {
        let data = try Data(contentsOf: url)
        do {
            return try JSONDecoder().decode(LexicaConfig.self, from: data)
        } catch {
            if isLikelyOldSchema(data) {
                throw ConfigError.oldSchema(url)
            }
            throw ConfigError.decodeFailed(url, error)
        }
    }

    public static func loadDefault(
        currentDirectoryPath: String = FileManager.default.currentDirectoryPath,
        executablePath: String? = nil
    ) throws -> LexicaConfig {
        try loadDefault(
            additionalSearchURLs: defaultBaseConfigURLs(
                currentDirectoryPath: currentDirectoryPath,
                executablePath: executablePath
            ),
            userConfigURL: userConfigURL
        )
    }

    public static func loadDefault(additionalSearchURLs: [URL] = [], userConfigURL: URL) throws -> LexicaConfig {
        let baseConfig = try loadFirstExisting(from: additionalSearchURLs)

        guard FileManager.default.fileExists(atPath: userConfigURL.path) else {
            return baseConfig
        }

        let userConfig = try load(from: userConfigURL)
        return baseConfig.merging(userConfig)
    }

    public static func defaultBaseConfigURLs(currentDirectoryPath: String, executablePath: String?) -> [URL] {
        var urls = [
            URL(fileURLWithPath: currentDirectoryPath)
                .appendingPathComponent("rules.json")
        ]

        if let executablePath {
            urls.append(
                URL(fileURLWithPath: executablePath)
                    .deletingLastPathComponent()
                    .appendingPathComponent("rules.json")
            )
        }

        urls.append(
            URL(fileURLWithPath: currentDirectoryPath)
                .appendingPathComponent("config/rules.json")
        )

        return urls
    }

    private static func loadFirstExisting(from urls: [URL]) throws -> LexicaConfig {
        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            return try load(from: url)
        }
        throw ConfigError.notFound
    }

    private static func isLikelyOldSchema(_ data: Data) -> Bool {
        guard let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains("\"senseContainer\"")
            || text.contains("\"parseMode\"")
            || text.contains("\"headwordSelector\"")
            || text.contains("\"css\"")
    }
}
