import FolioDomain
import FolioStorage
import Foundation

enum FolderTrouble: Equatable {
    case missing(path: String)
    case downloading(path: String, done: Int, total: Int)
    // 컨테이너는 있는데 다른 기기의 파일 목록이 아직 내려오지 않았다.
    case arriving

    var path: String? {
        switch self {
        case .missing(let path), .downloading(let path, _, _): path
        case .arriving: nil
        }
    }
}
