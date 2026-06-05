import Foundation

public enum ConfigError: Error {
    case notFound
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
        return try JSONDecoder().decode(LexicaConfig.self, from: data)
    }

    public static func loadDefault(additionalSearchURLs: [URL] = []) throws -> LexicaConfig {
        let urls = [userConfigURL] + additionalSearchURLs

        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            return try load(from: url)
        }

        throw ConfigError.notFound
    }
}
