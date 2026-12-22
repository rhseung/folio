import FolioDomain
import Testing

@testable import Folio

@MainActor @Suite struct PhoneTabTests {
    @Test func everySidebarPlaceIsATabOrInMore() {
        let tabs: [AppLink.Kind] = [.today, .lms]
        let more = AppLink.Kind.morePlaces.flatMap(\.self)
        // 변경 기록은 iPhone에 메뉴 막대가 없어 더보기에만 있다.
        #expect(Set(tabs + more) == Set(AppLink.Kind.sidebarPlaces + [.history]))
        #expect(tabs.count + more.count == AppLink.Kind.sidebarPlaces.count + 1)
        #expect(more.filter { $0 != .history } == AppLink.Kind.sidebarPlaces.filter { !tabs.contains($0) })
    }

    @Test func placesOutsideTheTabsLiveInMore() {
        for kind in AppLink.Kind.morePlaces.flatMap(\.self) {
            let screen = Screen(Navigator.Entry(link: .place(kind)))
            #expect(PhoneTab.home(of: screen) == .more)
            #expect(PhoneTab.root(of: screen) == nil)
        }
    }

    @Test func rootsBelongToTheirOwnTab() {
        for screen in [Screen.today, .lms, .more] { #expect(PhoneTab.root(of: screen) == PhoneTab.home(of: screen)) }
    }

    @Test func openTabsGoToTheTabTheyBelongTo() {
        let tabs = WindowTabs(Navigator(Navigator.Entry(link: .place(.grades))))
        tabs.open(Navigator(Navigator.Entry(link: .place(.today))))
        let grades = tabs.ids[0], today = tabs.ids[1]
        tabs.select(grades)
        let root: (PhoneTab) -> Navigator.Entry = {
            $0 == .lms ? Navigator.Entry(link: .place(.lms)) : Navigator.Entry(link: .place(.more))
        }
        tabs.settlePhone(root: root)
        #expect(tabs.phone[.today] == today)
        #expect(tabs.phone[.more] == grades)
        #expect(tabs.selected == grades)
        #expect(Set(tabs.phone.values).count == 4)
        let settled = tabs.phone
        tabs.settlePhone(root: root)
        #expect(tabs.phone == settled)
    }

    @Test func aTabWithNoPlaceGivesWayToItsHome() {
        let tabs = WindowTabs(Navigator(Navigator.Entry(link: .place(.today))))
        tabs.settlePhone { _ in Navigator.Entry(link: .place(.more)) }
        tabs.open(Navigator(Navigator.Entry(link: .place(.grades))))
        tabs.settlePhone { _ in Navigator.Entry(link: .place(.more)) }
        #expect(tabs.selected == tabs.phone[.more])
    }
}
