import FolioActions
import FolioStorage
import Foundation

struct CLIError: Error {
    var exit: Exit
    var message: String
    var candidates: [String] = []
    var hints: [String] = []
}

extension CLIError {
    init(_ e: ResolveError) {
        let exit: Exit =
            switch e.kind {
            case .notFound: .notFound
            case .usage: .usage
            case .rule: .rule
            }
        self.init(exit: exit, message: e.message, candidates: e.candidates, hints: e.hints)
    }
}
