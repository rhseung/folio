import FolioDomain
import SwiftUI

struct SelectOption<ID: Hashable>: Identifiable {
    let id: ID
    let label: String
    var detail: String?
    // 줄 끝에 붙는 짧은 수나 상태다. `detail`처럼 줄을 하나 더 쓰지 않는다.
    var badge: String?
    var section: String?
    var depth = 0
    var isDisabled = false
    var isFile = false
}
