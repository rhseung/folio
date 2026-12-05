import FolioCore
import FolioDomain
import Foundation

public protocol WholeFile: Codable {
    static func current(in ctx: ActionContext) throws -> Self
}

extension Settings: WholeFile {
    public static func current(in ctx: ActionContext) throws -> Settings { try ctx.settings() }
}

extension Catalog: WholeFile {
    public static func current(in ctx: ActionContext) throws -> Catalog { try ctx.catalog() }
}

extension JSONValue {
    // 파일 전체를 받는 액션(`WholeFile`)에 준 일부 칸을 지금 파일 위에 덮는다.
    public func overlaid(with patch: JSONValue) -> JSONValue {
        guard case .object(var base) = self, case .object(let p) = patch else { return patch }
        for (k, v) in p { base[k] = base[k].map { $0.overlaid(with: v) } ?? v }
        return .object(base)
    }
}
