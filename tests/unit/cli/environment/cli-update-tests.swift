import Foundation
import Testing

@testable import FolioCLI

struct CLIUpdateTests {
    static let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
    static let installed = URL(filePath: "/Users/someone/.local/lib/folio/folio")

    func situation(
        executable: URL = installed, mine: String = "0.10.3", app: String? = "0.10.4", hasCLI: Bool = true,
        environment: [String: String] = [:]
    ) -> CLIUpdate.Situation {
        CLIUpdate.Situation(
            executable: executable, home: Self.home, mine: mine, appVersion: app, appHasCLI: hasCLI, environment: environment)
    }

    @Test func updatesWhenTheAppMoved() {
        #expect(CLIUpdate.needsUpdate(situation()))
        // 앱이 옛 버전으로 돌아가도 앱과 같은 커밋으로 맞춘다.
        #expect(CLIUpdate.needsUpdate(situation(mine: "0.11.0")))
    }

    @Test func staysWhenTheVersionsMatch() {
        #expect(!CLIUpdate.needsUpdate(situation(app: "0.10.3")))
    }

    @Test func staysWithoutAnAppThatCarriesTheCLI() {
        #expect(!CLIUpdate.needsUpdate(situation(app: nil)))
        #expect(!CLIUpdate.needsUpdate(situation(hasCLI: false)))
    }

    @Test func leavesDevelopmentBuildsAlone() {
        #expect(!CLIUpdate.needsUpdate(situation(mine: "0.0.0")))
        #expect(!CLIUpdate.needsUpdate(situation(executable: URL(filePath: "/repo/.build/debug/folio"))))
    }

    @Test func runsOncePerCall() {
        #expect(!CLIUpdate.needsUpdate(situation(environment: [CLIUpdate.doneKey: "1"])))
    }
}
