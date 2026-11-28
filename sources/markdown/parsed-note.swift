import Markdown

public struct ParsedNote {
    public var frontmatter: Frontmatter
    public var body: String
    public var document: Document
    public var links: [WikiLink]
    public var blockIDs: [String]
    var sourceLine: [Int]
    let bodyLines: [Substring]

    public init(_ text: String) {
        (frontmatter, body) = Frontmatter.split(text)
        let protected = MathProtection.protectMapped(body)
        document = Document(parsing: NoteSyntax.masked(protected.text))
        sourceLine = protected.origin
        bodyLines = body.split(separator: "\n", omittingEmptySubsequences: false)
        links = WikiLink.all(in: body)
        blockIDs = body.matches(of: /\s\^([A-Za-z0-9-]+)\s*$/.anchorsMatchLineEndings()).map { String($0.1) }
    }

    public func lines(of node: Markup) -> ClosedRange<Int>? {
        guard let range = node.range, range.upperBound.line <= sourceLine.count else { return nil }
        let first = sourceLine[range.lowerBound.line - 1]
        var last = sourceLine[range.upperBound.line - 1]
        guard first >= 1, first <= last, last <= bodyLines.count else { return nil }
        while last > first, bodyLines[last - 1].allSatisfy(\.isWhitespace) { last -= 1 }
        return first...last
    }

    public func source(_ lines: ClosedRange<Int>) -> String {
        bodyLines[(lines.lowerBound - 1)...(lines.upperBound - 1)].joined(separator: "\n")
    }

    public var text: String {
        frontmatter.render(body: body)
    }

    // 콜아웃의 머리 줄을 뺀 본문이다. 인용 표시(`>`)를 떼고, 마지막 줄의 블록 ID는 본문이 아니라서 따로 돌려준다.
    public func calloutBody(_ quote: BlockQuote) -> (text: String, blockID: String?)? {
        guard let lines = lines(of: quote) else { return nil }
        var body = bodyLines[(lines.lowerBound - 1)...(lines.upperBound - 1)].dropFirst().map { row in
            let quoted = row.drop { $0 == " " }
            guard quoted.hasPrefix(">") else { return String(quoted) }
            let rest = quoted.dropFirst()
            return String(rest.hasPrefix(" ") ? rest.dropFirst() : rest)
        }
        var id: String?
        if let last = body.indices.last { (body[last], id) = BlockID.strip(body[last]) }
        return (body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), id)
    }
}
