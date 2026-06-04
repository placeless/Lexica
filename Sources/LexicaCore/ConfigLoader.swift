// Sources/LexicaCore/ConfigLoader.swift
import Foundation

public enum ConfigError: Error {
    case notFound
}

public struct ConfigLoader {
    public static func load() throws -> LexicaConfig {
        // 1. 用户覆盖
        let userConfig = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/lexica/rules.json")

        if FileManager.default.fileExists(atPath: userConfig.path) {
            let data = try Data(contentsOf: userConfig)
            return try JSONDecoder().decode(LexicaConfig.self, from: data)
        }

        // 2. 编译进 bundle 的默认配置
        if let url = Bundle.module.url(forResource: "rules", withExtension: "json") {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(LexicaConfig.self, from: data)
        }

        throw ConfigError.notFound
    }
}