import Foundation

public enum ConfigError: Error {
    case notFound
}

public struct ConfigLoader {
    public static func load() throws -> LexicaConfig {
        let userConfig = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/lexica/rules.json")

        guard FileManager.default.fileExists(atPath: userConfig.path) else {
            throw ConfigError.notFound
        }

        let data = try Data(contentsOf: userConfig)
        return try JSONDecoder().decode(LexicaConfig.self, from: data)
    }
}
