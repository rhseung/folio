import ArgumentParser
import FolioActions
import FolioDomain
import FolioStorage
import Foundation

struct BookletCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "booklet", abstract: String(localized: .bookletAbstract),
        subcommands: subcommandTypes)
}
