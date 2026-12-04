import Foundation
import Synchronization

// 제안은 답의 사본에서 한 번 돌고(`folio mcp --propose`), 승인하면 앱에서 다시 돈다. 액션이 안에서 만드는 항목(자료, 문제집,
// 회차)의 ID를 무작위로 정하면 두 실행의 ID가 달라서, 미리 실행에서 본 ID를 가리키는 뒤의 제안이 적용할 때 없는 항목을
// 가리킨다. 그래서 제안을 돌릴 때는 제안 ID를 씨앗으로 두고, 새 ID를 씨앗과 항목의 열쇠와 그 열쇠가 나온 횟수로 정한다.
// 열쇠를 종류(`"unit"`)나 경로(`"material:Lectures/05.pdf"`)로 나누는 것은, 사본과 앱의 폴더가 조금 달라 한 종류를 더
// 만들어도 다른 종류의 ID가 밀리지 않게 하기 위해서다.
public enum NewID {
    public final class Seed: Sendable {
        let base: UUID
        private let counts = Mutex<[String: Int]>([:])

        init(_ base: UUID) { self.base = base }

        func next(_ key: String) -> UUID {
            let n = counts.withLock { counts -> Int in
                defer { counts[key, default: 0] += 1 }
                return counts[key, default: 0]
            }
            return ContentHash.uuid(of: "\(base.uuidString)/\(key)/\(n)")
        }
    }

    @TaskLocal static var seed: Seed?

    public static func make(_ key: String) -> UUID {
        seed?.next(key) ?? UUID()
    }

    // 실행마다 셈을 새로 시작한다. 같은 제안을 미리 실행과 실제 실행에서 두 번 돌려도 같은 ID가 나와야 한다.
    public static func seeded<T>(by base: UUID?, _ body: () throws -> T) rethrows -> T {
        guard let base else { return try body() }
        return try $seed.withValue(Seed(base)) { try body() }
    }
}
