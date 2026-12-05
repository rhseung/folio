import Foundation
import GRDB

// 하고 싶은 일을 적은 말로 명령을 찾는다. 명령줄의 `folio help <말>`과 MCP·패널의 `action_search`가 같은 순위를 쓴다.
public enum CommandFinder {
    public struct Entry: Sendable {
        public var path: String
        public var abstract: String
        public var phrases: String
        public var body: String

        public init(path: String, abstract: String, phrases: String, body: String) {
            (self.path, self.abstract, self.phrases, self.body) = (path, abstract, phrases, body)
        }
    }

    public struct Request: Sendable {
        public var words: [String]
        public var terms: Set<String>
    }

    // 낱말 끝의 조사와 어미를 떼고, 요청에 든 말의 동의어(명령 낱말)를 더한다.
    public static func request(_ text: String, synonyms: [(String, [String])]) -> Request {
        let text = text.lowercased().precomposedStringWithCanonicalMapping
        let words = text.split(whereSeparator: \.isWhitespace).map { w in
            String(w).replacing(/(으로|하기|하고|해줘|하는|어요|에요|을|를|이|가|은|는|에|의|로|해|기|어|아|음|대|래|야|지|냐|줘|요)$/, with: "")
        }.filter { !$0.isEmpty }
        return Request(words: words, terms: Set(words + synonyms.filter { text.contains($0.0) }.flatMap(\.1)))
    }

    // BM25(SQLite FTS5)로 명령의 경로, 요약, 구절, 도움말을 10 : 5 : 8 : 1로 가중한다. 요청의 낱말과 동의어를 OR로 잇고,
    // 낱말은 접두어로 맞으므로 `과제`가 `과제를`을 찾는다. 결과는 `entries`의 위치와 점수다.
    public static func rank(_ request: Request, in entries: [Entry], limit: Int) -> [(index: Int, score: Double)] {
        guard !request.terms.isEmpty else { return [] }
        let query = request.terms.sorted().map { "\"" + $0.replacing("\"", with: "\"\"") + "\"*" }.joined(separator: " OR ")
        do {
            let db = try DatabaseQueue()
            return try db.write { db in
                try db.execute(sql: "CREATE VIRTUAL TABLE c USING fts5(path, abstract, phrases, body, tokenize='unicode61')")
                for e in entries {
                    try db.execute(sql: "INSERT INTO c VALUES (?, ?, ?, ?)", arguments: [e.path, e.abstract, e.phrases, e.body])
                }
                // 같은 요청이 늘 같은 목록을 내도록 동점은 앞선 명령이 이긴다.
                return try Row.fetchAll(
                    db, sql: "SELECT rowid, bm25(c, 10.0, 5.0, 8.0, 1.0) AS s FROM c WHERE c MATCH ? ORDER BY s, rowid LIMIT ?",
                    arguments: [query, limit]
                ).map { (($0["rowid"] as Int) - 1, $0["s"] as Double) }
            }
        } catch {
            return []
        }
    }
}
