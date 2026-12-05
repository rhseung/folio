import Foundation

// 사람이 터미널에 있을 때 여러 후보 중 하나를 고르게 한다. CLI만 이것을 주고, 앱과 에이전트는 후보를 오류로 받는다.
public protocol Picking {
    static var allowed: Bool { get }
    static func choose(_ lines: [String], prompt: String) -> String?
}
