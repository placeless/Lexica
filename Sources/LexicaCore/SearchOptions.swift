import Foundation

public struct SearchOptions {
    public let exactMatchLimit: Int
    public let prefixMatchLimit: Int

    public init(exactMatchLimit: Int = 20, prefixMatchLimit: Int = 20) {
        self.exactMatchLimit = exactMatchLimit
        self.prefixMatchLimit = prefixMatchLimit
    }
}
