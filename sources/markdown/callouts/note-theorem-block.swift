import Foundation
import Markdown

// 노트의 정리류 콜아웃(정리, 명제, 따름정리, 보조정리처럼 증명이 붙는 종류) 하나와 바로 뒤에 붙은 증명이다. 증명 문제집은 이 블록을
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
                // 증명은 같은 자리의 바로 다음 블록일 때만 이 정리의 것이다. 미리보기가 증명을 정리에 붙여 그리는 규칙과 같다.
                let next = nodes.indices.contains(i + 1) ? nodes[i + 1] as? BlockQuote : nil
                let proof = next.flatMap { $0.calloutHeader?.type == CalloutKind.proof ? note.calloutBody($0)?.text : nil }
                found.append(NoteTheoremBlock(type: header.type, name: name, body: body, proof: proof.flatMap { $0.isEmpty ? nil : $0 }))
            }
        }
        walk(Array(note.document.children))
        return found
    }
}
