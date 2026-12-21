public enum FirstRunStep: String, CaseIterable, Sendable, Hashable, Comparable {
    case welcome, folder, term, profile, permissions, claude, cli

    // CLI는 Mac 앱 번들에만 들어 있다. iPad와 iPhone의 첫 실행 설정에는 그 단계가 없다.
    public static var shown: [FirstRunStep] {
        #if os(macOS)
        allCases
        #else
        allCases.filter { $0 != .cli }
        #endif
    }

    public var isOptional: Bool { self > .folder }

    public var next: FirstRunStep? { Self.shown.firstIndex(of: self).flatMap { Self.shown.dropFirst($0 + 1).first } }
    public var previous: FirstRunStep? { Self.shown.firstIndex(of: self).flatMap { $0 > 0 ? Self.shown[$0 - 1] : nil } }

    public func isReachable(folderOpen: Bool) -> Bool { self <= .folder || folderOpen }

    public static func < (a: Self, b: Self) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}
