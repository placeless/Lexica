import Foundation
import LexicaCore

let query = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : ""

let result = LexicaCommandSupport.run(
    word: query,
    customConfigPath: nil,
    alfred: true,
    executablePath: CommandLine.arguments[0]
)
print(result.stdout, terminator: "")
