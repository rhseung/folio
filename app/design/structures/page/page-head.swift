import SwiftUI

// 페이지의 머리와 그 페이지의 단추다. iPhone에서는 단추를 머리 아래의 한 줄로 내린다.
struct PageHead<Header: View, Actions: View>: View {
    @ViewBuilder var header: Header
    @ViewBuilder var actions: Actions
    @Environment(\.phoneShell) private var phone

    var body: some View {
        if phone {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                header
                HStack(spacing: Theme.Space.s) { actions }
            }
        } else {
            HStack(alignment: .bottom) {
                header
                Spacer(minLength: Theme.Space.m)
                actions
            }
        }
    }
}
