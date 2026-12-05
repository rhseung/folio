import Foundation

// CLI는 이 오류를 종료 코드가 있는 오류로 바꿔 보이고, 패널은 도구 결과로 Claude에게 돌려준다.
public struct ResolveError: Error, Equatable, Sendable {
    public enum Kind: Sendable { case notFound, usage, rule }
    public var kind: Kind
    public var message: String
    public var candidates: [String]
    public var hints: [String]

    public init(_ kind: Kind, message: String, candidates: [String] = [], hints: [String] = []) {
        self.kind = kind
        self.message = message
        self.candidates = candidates
        self.hints = hints
    }

    public var text: String {
        ([message] + candidates.map { "  " + $0 } + hints).joined(separator: "\n")
    }

    public static func needCourse(_ ref: String) -> ResolveError {
        ResolveError(.usage, message: String(localized: .resolveNeedCourse(ref)))
    }

    public static func notFound(_ what: String, _ ref: String) -> ResolveError {
        ResolveError(.notFound, message: String(localized: .resolveNotFound(what, ref)))
    }
}
