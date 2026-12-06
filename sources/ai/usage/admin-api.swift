import FolioCore
import Foundation

// 관리자 키로 읽는 Usage and Cost Analytics API다. SDK가 없어 문서의 HTTP 형식 그대로 부른다.
public struct AdminAPI: Sendable {
    static let base = "https://api.anthropic.com/v1/organizations"  // strings: data, API URL
    static let beta = "analytics-usage-cost-2026-08-24"

    public enum Report: String, Sendable { case usage, cost }

    let key: @Sendable () -> String?
    let session: URLSession

    public init(key: @escaping @Sendable () -> String?, session: URLSession = .shared) {
        self.key = key
        self.session = session
    }

    public struct Page: Sendable, Equatable {
        public var rows: [JSONValue] = []
        // 여기까지의 값이 다 집계됐다. 그 뒤의 날은 아직 모자란다.
        public var refreshedAt: Date?
    }

    struct Reply {
        let status: Int
        let body: JSONValue
        let raw: Data
    }

    func get(_ path: String, _ query: [URLQueryItem]) async throws -> Reply {
        guard let key = key(), !key.isEmpty else { throw ClaudeError.missingAPIKey }
        var parts = URLComponents(string: Self.base + path)
        parts?.queryItems = query
        guard let url = parts?.url else { throw ClaudeError.invalidOutput(path) }
        var r = URLRequest(url: url)
        r.setValue(key, forHTTPHeaderField: "x-api-key")
        r.setValue(ClaudeAPI.version, forHTTPHeaderField: "anthropic-version")
        r.setValue(Self.beta, forHTTPHeaderField: "anthropic-beta")
        let (data, response) = try await session.data(for: r)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return Reply(status: status, body: (try? JSONDecoder().decode(JSONValue.self, from: data)) ?? .null, raw: data)
    }

    // 한 보고서의 모든 쪽을 읽는다. `bucketed`면 하루씩 나눈다. 쪽 표시가 낡았다는 410은 그사이 집계가 새로 돌았다는 뜻이라
    // 처음부터 한 번 다시 읽는다.
    public func rows(
        _ report: Report, from start: Date, to end: Date, daily: Bool = false, groupBy: [String] = [], apiKey: String? = nil
    ) async throws -> Page {
        let format = ISO8601DateFormatter()
        var query = [
            URLQueryItem(name: "starting_at", value: format.string(from: start)),
            URLQueryItem(name: "ending_at", value: format.string(from: end)),
            URLQueryItem(name: "limit", value: "1000"),
        ]
        if daily { query += [URLQueryItem(name: "time_bucket_width", value: "1d"), URLQueryItem(name: "order_by", value: "time")] }
        query += groupBy.map { URLQueryItem(name: "group_by[]", value: $0) }
        if let apiKey { query.append(URLQueryItem(name: "api_key_ids[]", value: apiKey)) }
        var restarted = false
        var page = Page()
        var cursor: String?
        while true {
            let reply = try await get(
                "/analytics/\(report.rawValue)", query + (cursor.map { [URLQueryItem(name: "page", value: $0)] } ?? []))
            let (status, body, raw) = (reply.status, reply.body, reply.raw)
            if status == 410, !restarted {
                restarted = true
                page = Page()
                cursor = nil
                continue
            }
            guard status == 200 else { throw ClaudeError.from(status: status, body: raw) }
            if case .array(let rows)? = body["data"] { page.rows += rows }
            if case .string(let at)? = body["data_refreshed_at"] { page.refreshedAt = Self.date(at) }
            guard body["has_more"] == .bool(true), case .string(let next)? = body["next_page"] else { return page }
            cursor = next
        }
    }

    // Claude를 부르는 키의 ID다. 키 목록에는 끝 글자만 보이는 힌트가 있으므로 그 끝이 같은 키를 찾는다. 하나로 정해지지 않으면
    // nil이고, 그때는 조직 전체만 보인다.
    public func keyID(endingWith suffix: String) async throws -> String? {
        guard !suffix.isEmpty else { return nil }
        var found: [String] = []
        var after: String?
        while true {
            let query =
                [URLQueryItem(name: "limit", value: "1000"), URLQueryItem(name: "status", value: "active")]
                + (after.map { [URLQueryItem(name: "after_id", value: $0)] } ?? [])
            let reply = try await get("/api_keys", query)
            let (status, body, raw) = (reply.status, reply.body, reply.raw)
            guard status == 200 else { throw ClaudeError.from(status: status, body: raw) }
            guard case .array(let rows)? = body["data"] else { break }
            for row in rows {
                if case .string(let hint)? = row["partial_key_hint"], hint.hasSuffix(suffix), case .string(let id)? = row["id"] {
                    found.append(id)
                }
            }
            guard body["has_more"] == .bool(true), case .string(let last)? = body["last_id"] else { break }
            after = last
        }
        return found.count == 1 ? found[0] : nil
    }

    static func date(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions.insert(.withFractionalSeconds)
        return plain.date(from: text) ?? fractional.date(from: text)
    }
}
