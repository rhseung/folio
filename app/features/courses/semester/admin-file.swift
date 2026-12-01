import Foundation

struct AdminFile: Identifiable {
    let url: URL
    var id: URL { url }
}
