import SwiftUI

struct ModelOption: Identifiable, Hashable {
    let id: String
    let name: String
    // 에셋 이름이다. 로고가 없는 계열은 이름만 보인다.
    var logo: String?
    // 메뉴에서 이름 아래 붙는 줄이다(값).
    var detail: String?
}
