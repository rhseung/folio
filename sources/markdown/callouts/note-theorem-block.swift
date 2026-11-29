import Foundation
import Markdown

// 노트의 정리류 콜아웃(정리, 명제, 따름정리, 보조정리처럼 증명이 붙는 종류) 하나와 그 뒤의 증명이다. 증명 문제집은 이 블록을
// 문제로, 증명을 풀이로 쓴다(#577). 글은 노트에 쓴 마크다운 그대로다. 목록 안의 콜아웃도 찾는다. 계획이 증명 단계를 둘지 볼 때
// (`CalloutScan.hasProvable`) 그 콜아웃도 세기 때문이다.
public struct NoteTheoremBlock: Equatable, Sendable {
    public var type: String
    // 미리보기가 머리에 보이는 이름과 제목이다("Theorem 4.1 Gale–Shapley", "Lemma 2"). 노트 안에서 겹치지 않아, 문제가 이 이름으로
    // 자기 블록을 다시 찾는다.
    public var name: String
    public var body: String
    public var proof: String?

    public init(type: String, name: String, body: String, proof: String? = nil) {
        self.type = type
        self.name = name
        self.body = body
        self.proof = proof
    }

    public static func all(in text: String, callouts: CalloutTable = .standard) -> [NoteTheoremBlock] {
        let note = ParsedNote(text)
        var found: [NoteTheoremBlock] = []
        var counters: [String: Int] = [:], names: [String: Int] = [:]
        func walk(_ nodes: [Markup]) {
            for (i, node) in nodes.enumerated() {
                guard let quote = node as? BlockQuote, let header = quote.calloutHeader else {
                    walk(Array(node.children))
                    continue
                }
                guard callouts.provable(header.type) else { continue }
                // 번호는 미리보기(`HTMLRenderer.callout`)와 같은 규칙으로 센다. 본문이 없어 문제가 되지 않는 블록도 번호는 쓴다.
                var label = header.type.prefix(1).uppercased() + header.type.dropFirst()
                var title = header.title
                if callouts.numbered(header.type) {
                    if let explicit = header.explicitNumber {
                        label += " " + explicit
                        title = header.titleWithoutNumber
                    } else {
                        counters[header.type, default: 0] += 1
                        label += " \(counters[header.type, default: 0])"
                    }
                }
                guard let body = note.calloutBody(quote)?.text, !body.isEmpty else { continue }
                title = title.trimmingCharacters(in: .whitespaces)
                var name = title.isEmpty ? label : label + " " + title
                names[name, default: 0] += 1
                if let n = names[name], n > 1 { name += " (\(n))" }
                let proof = Self.proof(after: i, in: nodes).flatMap { note.calloutBody($0)?.text }
                found.append(NoteTheoremBlock(type: header.type, name: name, body: body, proof: proof.flatMap { $0.isEmpty ? nil : $0 }))
            }
        }
        walk(Array(note.document.children))
        return found
    }

    // 정리의 증명은 같은 자리에서 그 뒤에 처음 나오는 콜아웃이 증명일 때 그 콜아웃이다. 미리보기가 증명을 정리에 붙여 그리는
    // 규칙(바로 다음 블록)보다 넓다. 정리 노트는 정리와 증명 사이에 그림과 그 설명 목록을 두므로, 바로 다음 블록만 보면 증명을
    // 하나도 잇지 못한다. 다른 콜아웃이나 제목, 가로줄이 먼저 나오면 그 뒤의 증명은 이 정리의 것이 아니다. 목록 안에 든
    // 콜아웃도 사이에 낀 콜아웃이다. 이 파일은 목록 안의 콜아웃도 정리로 찾으므로, 건너뛰면 그 정리 뒤의 증명이 앞 정리에 붙는다.
    private static func proof(after index: Int, in nodes: [Markup]) -> BlockQuote? {
        for node in nodes[(index + 1)...] {
            if node is Heading || node is ThematicBreak { return nil }
            guard let quote = node as? BlockQuote, let header = quote.calloutHeader else {
                if holdsCallout(node) { return nil }
                continue
            }
            return header.type == CalloutKind.proof ? quote : nil
        }
        return nil
    }

    private static func holdsCallout(_ node: Markup) -> Bool {
        node.children.contains { ($0 as? BlockQuote)?.calloutHeader != nil || holdsCallout($0) }
    }
}
