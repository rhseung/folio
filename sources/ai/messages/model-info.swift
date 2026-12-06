import FolioCore
import FolioDomain
import Foundation

// Models API(`GET /v1/models`)가 알려 주는 모델 하나다. 앱은 모델의 이름과 능력을 적어 두지 않고 이 값만 쓴다.
public struct ModelInfo: Sendable, Equatable {
    public var id: String
    public var name: String
    public var createdAt: String
    public var adaptiveThinking: Bool
    // 이 모델이 받는 effort 단계다. effort를 받지 않는 모델은 비어 있다.
    public var efforts: [Effort]

    public init(id: String, name: String, createdAt: String = "", adaptiveThinking: Bool = true, efforts: [Effort] = Effort.allCases) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.adaptiveThinking = adaptiveThinking
        self.efforts = efforts
    }

    init?(_ json: JSONValue) {
        guard case .string(let id)? = json["id"] else { return nil }
        func supported(_ node: JSONValue?) -> Bool { node?["supported"] == .bool(true) }
        let capabilities = json["capabilities"]
        self.id = id
        if case .string(let name)? = json["display_name"] { self.name = Self.short(name) } else { self.name = ModelName.display(id) }
        if case .string(let at)? = json["created_at"] { createdAt = at } else { createdAt = "" }
        adaptiveThinking = supported(capabilities?["thinking"]?["types"]?["adaptive"])
        let effort = capabilities?["effort"]
        efforts = supported(effort) ? Effort.allCases.filter { supported(effort?[$0.rawValue]) } : []
    }

    // 모든 이름이 "Claude "로 시작해서 칩과 메뉴에서는 뗀다.
    static func short(_ name: String) -> String {
        name.hasPrefix("Claude ") ? String(name.dropFirst("Claude ".count)) : name  // strings: data, API display name prefix
    }

    // Folio의 요청은 adaptive thinking과 effort로만 생각의 깊이를 정한다. 둘 중 하나라도 받지 않는 모델에 보내면 거절된다.
    public var usable: Bool { adaptiveThinking && !efforts.isEmpty }

    // 고른 단계를 받지 않으면 그 아래에서 가장 가까운 단계를, 아래에 없으면 가장 낮은 단계를 쓴다.
    public func effort(nearest wanted: Effort) -> Effort {
        guard !efforts.isEmpty, !efforts.contains(wanted) else { return wanted }
        let order = Effort.allCases
        let rank = order.firstIndex(of: wanted) ?? 0
        return efforts.last { (order.firstIndex(of: $0) ?? 0) < rank } ?? efforts[0]
    }

    // 모델 메뉴의 차례다. 쓸 수 있는 모델을 새 것부터 보이고, 작업 표에 이미 있는데 목록에 없는 모델(목록을 아직 못 읽었거나
    // 내려간 모델)은 고른 값이 사라지지 않게 뒤에 붙인다.
    public static func menu(_ listed: [ModelInfo], chosen: [String]) -> [ModelInfo] {
        let usable = listed.filter(\.usable).sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
        let known = Set(usable.map(\.id))
        return usable
            + chosen.filter { !known.contains($0) }.map { id in
                listed.first { $0.id == id } ?? ModelInfo(id: id, name: ModelName.display(id))
            }
    }
}
