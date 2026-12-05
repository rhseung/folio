import FolioActions
import FolioDomain
import FolioStorage
import Foundation

extension Resolver {
    func many(_ given: [String], from names: [String], what: String) throws -> [String] {
        guard given.isEmpty else { return given }
        let picked = Picker.chooseMany(names, prompt: what)
        guard picked.isEmpty else { return picked }
        throw CLIError(exit: .usage, message: String(localized: .resolveNeedMany(what)), hints: [String(localized: .resolvePickManyHint)])
    }

}
