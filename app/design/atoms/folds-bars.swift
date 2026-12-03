import SwiftUI

// 지금 화면이 스크롤로 막대를 접는지를 iPhone 틀에 알린다.
struct FoldsBars: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
