import ArgumentParser
import FolioActions
import FolioDomain
import Foundation

struct HistoryCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "history", abstract: String(localized: .historyAbstract), subcommands: subcommandTypes)
}
