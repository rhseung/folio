#if DEBUG && os(macOS)
import AppKit
import FolioDomain
import SwiftUI

// 탭을 고른 뒤 main thread가 멈춘 가장 긴 시간을 잰다. 화면을 다시 만드는 탭(`evicted`)과 남겨 둔 탭(`kept`)을 따로 잰다.
@MainActor enum TabSwitchProbe {
    static let file = ProcessInfo.processInfo.environment["FOLIO_TAB_SWITCH"].map { URL(filePath: $0) }

    static func run(tabs: WindowTabs, workspace: Workspace) async {
        guard let file else { return }
        // 뒤에 띄운 앱은 App Nap이 타이머를 늦춰 잰 값이 멈춘 시간이 아니라 잠든 시간이 된다.
        let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "tab switch probe")
        defer { ProcessInfo.processInfo.endActivity(awake) }
        for _ in 0..<20 where workspace.currentCourses.isEmpty { try? await Task.sleep(for: .seconds(0.5)) }
        let courses = workspace.currentCourses
        var entries: [(String, Navigator.Entry)] = [
            ("plan", Navigator.Entry(link: .place(.plan))), ("grades", Navigator.Entry(link: .place(.grades))),
        ]
        for course in courses.prefix(2) {
            entries.append(("course", Navigator.Entry(link: .course(course.id), course: course.id)))
            if let note = course.file.notes.first {
                entries.append(("note", Navigator.Entry(link: AppLink(.note, note.id), course: course.id)))
            }
            if let pdf = course.file.materials.first(where: { $0.path.lowercased().hasSuffix(".pdf") }) {
                entries.append(("pdf", Navigator.Entry(link: AppLink(.material, pdf.id), course: course.id)))
            }
        }
        var names = [tabs.selected: "today"]
        for (name, entry) in entries {
            tabs.open(Navigator(entry))
            names[tabs.selected] = name
            try? await Task.sleep(for: .seconds(2))
        }
        var log = ""
        for (label, policy) in [
            ("kept", TabKeep.Policy(limit: 1000, idle: .infinity)), ("evicted", TabKeep.Policy(limit: 0, idle: .infinity)),
        ] {
            tabs.policy = policy
            for _ in 0..<2 {
                for id in tabs.ids {
                    let stall = await stall { tabs.select(id) }
                    log += "\(label) \(names[id] ?? "?") \(Int(stall * 1000))ms\n"
                }
            }
        }
        // folio:not-an-action debug measurements, outside the GIST folder
        try? log.write(to: file, atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private static func stall(_ act: () -> Void) async -> Double {
        var last = CACurrentMediaTime()
        var longest = 0.0
        act()
        for _ in 0..<150 {
            try? await Task.sleep(for: .milliseconds(10))
            let now = CACurrentMediaTime()
            longest = max(longest, now - last - 0.01)
            last = now
        }
        return longest
    }
}
#endif
