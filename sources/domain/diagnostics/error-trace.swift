import Foundation

// 오류와 그 하위 오류의 도메인과 코드다. 진단 보고에 남기므로 설명(파일 경로와 이름이 든다)은 담지 않는다.
public struct ErrorTrace: Codable, Hashable, Sendable {
    public struct Link: Codable, Hashable, Sendable {
        public var domain: String
        public var code: Int

        public init(domain: String, code: Int) {
            self.domain = domain
            self.code = code
        }
    }

    public var links: [Link]

    public init(links: [Link]) { self.links = links }

    public init(_ error: any Error) {
        var links: [Link] = []
        var next: [NSError] = [error as NSError]
        // userInfo가 자기를 다시 가리키는 오류가 있어도 끝나도록 깊이를 막는다.
        while let error = next.first, links.count < 8 {
            next.removeFirst()
            links.append(Link(domain: error.domain, code: error.code))
            next += Self.underlying(error)
        }
        self.links = links
    }

    public var text: String { links.map { "\($0.domain) \($0.code)" }.joined(separator: " < ") }

    static func underlying(_ error: NSError) -> [NSError] {
        [error.userInfo[NSUnderlyingErrorKey] as? NSError].compactMap(\.self)
            + (error.userInfo[NSMultipleUnderlyingErrorsKey] as? [NSError] ?? [])
    }
}
