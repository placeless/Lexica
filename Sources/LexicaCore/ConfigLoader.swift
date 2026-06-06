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
        try loadDefault(executablePath: CommandLine.arguments.first)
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
        executablePath: String? = nil
    ) throws -> LexicaConfig {
        try loadDefault(
            bundledConfigURL: defaultBundledConfigURL(executablePath: executablePath),
            userConfigURL: userConfigURL
        )
    }

    public static func loadDefault(bundledConfigURL: URL?, userConfigURL: URL) throws -> LexicaConfig {
        let bundledConfig = try bundledConfigURL.flatMap { url -> LexicaConfig? in
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return try load(from: url)
        }

        let userConfig = try FileManager.default.fileExists(atPath: userConfigURL.path)
            ? load(from: userConfigURL)
            : nil

        switch (bundledConfig, userConfig) {
        case let (base?, override?):
            return base.merging(override)
        case let (base?, nil):
            return base
        case let (nil, override?):
            return override
        case (nil, nil):
            throw ConfigError.notFound
        }
    }

    public static func defaultBundledConfigURL(executablePath: String?) -> URL? {
        guard let executablePath else { return nil }
        return URL(fileURLWithPath: executablePath)
            .deletingLastPathComponent()
            .appendingPathComponent("rules.json")
    }

    private static func isLikelyOldSchema(_ data: Data) -> Bool {
        guard let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains("\"senseContainer\"")
            || text.contains("\"parseMode\"")
            || text.contains("\"headwordSelector\"")
            || text.contains("\"css\"")
    }
}
