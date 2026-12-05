import Foundation
import Synchronization

// 앱은 폴더를 다시 읽을 때마다, 액션은 실행할 때마다 `course.json`과 기기별 로그를 읽는다. 과목 33개(7.8MB)의 `course.json`을
// 모두 읽는 데 릴리스 빌드로 0.7초가 걸렸고, 제안 하나를 적용할 때마다 1MB 파일을 다시 읽었다. 그래서 크기, 수정 시각, 파일 번호가
// 같은 파일은 읽은 값을 다시 쓴다. 원자적 쓰기는 파일을 바꿔 넣으므로 파일 번호가 바뀌고, 로그에 줄을 더하면 크기가 바뀌며,
// 다른 기기나 CLI가 쓴 파일도 이 셋 중 하나가 바뀐다.
final class StampCache<Value: Sendable>: Sendable {
    struct Stamp: Equatable {
        var size: Int
        var modified: Date
        var file: Int
    }

    // 미리 실행(`StagedFolder`)은 답마다 폴더 사본을 만들어 경로가 계속 새로 생기므로, 너무 많아지면 비운다.
    static var limit: Int { 256 }
    private let remembered = Mutex<[String: (stamp: Stamp, value: Value)]>([:])

    static func stamp(of url: URL) -> Stamp? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)),
            let size = (attributes[.size] as? NSNumber)?.intValue, let modified = attributes[.modificationDate] as? Date,
            let file = (attributes[.systemFileNumber] as? NSNumber)?.intValue
        else { return nil }
        return Stamp(size: size, modified: modified, file: file)
    }

    func load(_ url: URL, read: () throws -> Value) throws -> Value {
        let key = url.standardizedFileURL.path(percentEncoded: false)
        // 읽기 전에 잰다. 읽는 사이에 파일이 바뀌면 다음 읽기에서 시각이 맞지 않아 다시 읽는다.
        guard let stamp = Self.stamp(of: url) else { return try read() }
        if let known = remembered.withLock({ $0[key] }), known.stamp == stamp { return known.value }
        let value = try read()
        remembered.withLock { all in
            if all.count >= Self.limit { all.removeAll() }
            all[key] = (stamp, value)
        }
        return value
    }

    // 쓴 값을 바로 기억하지 않는다. 쓴 뒤에 시각을 재는 사이 다른 기기의 파일이 들어오면 그 시각에 이 값이 묶이기 때문이다.
    func forget(_ url: URL) {
        let key = url.standardizedFileURL.path(percentEncoded: false)
        _ = remembered.withLock { $0.removeValue(forKey: key) }
    }
}
