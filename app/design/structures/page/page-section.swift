import SwiftUI

// iPhone에서 화면이 어디에 딸렸는지와 같은 자리의 다른 페이지다. 페이지의 머리가 제목 위와 아래에 그린다.
struct PageSection {
    let eyebrow: String
    let tint: Color
    var title: String?
    var pages: [(String, String)] = []
    var selection: Binding<String> = .constant("")
}

extension EnvironmentValues {
    @Entry var pageSection: PageSection?
}
