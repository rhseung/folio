import ArgumentParser
import FolioActions
import FolioDomain
import Foundation

struct ScholarshipCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "scholarship", abstract: String(localized: .scholarshipAbstract),
        subcommands: subcommandTypes)
}
