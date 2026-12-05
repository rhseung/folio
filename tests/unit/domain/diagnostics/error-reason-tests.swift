import FolioDomain
import Foundation
import Testing

struct ErrorReasonTests {
    enum Plain: Error { case broke(path: String) }

    struct Explained: ExplainedError {
        var reason: ErrorReason { .newerVersion }
    }

    struct Described: LocalizedError {
        var errorDescription: String? { "녹음을 시작하지 못했습니다" }
    }

    // 2026-12-05에 앱이 보인 오류와 같은 꼴이다. iCloud 동기화가 디스크가 가득 차 xattr를 쓰지 못했다.
    static let fullDisk = NSError(
        domain: NSPOSIXErrorDomain, code: Int(ENOSPC),
        userInfo: [
            NSUnderlyingErrorKey: NSError(domain: "libfssync.VFSFileError", code: 9, userInfo: ["NSDebugDescription": "cannotSetXattr"])
        ])

    @Test func aFullDiskIsReadFromTheErrorOrItsUnderlyingError() {
        #expect(ErrorReason(Self.fullDisk) == .diskFull)
        let wrapped = NSError(domain: NSCocoaErrorDomain, code: NSFileReadUnknownError, userInfo: [NSUnderlyingErrorKey: Self.fullDisk])
        #expect(ErrorReason(wrapped) == .diskFull)
        #expect(ErrorReason(CocoaError(.fileWriteOutOfSpace)) == .diskFull)
    }

    @Test func commonFileAndNetworkErrorsHaveTheirOwnReason() throws {
        #expect(ErrorReason(CocoaError(.fileReadNoSuchFile)) == .missing)
        #expect(ErrorReason(CocoaError(.fileReadNoPermission)) == .noPermission)
        #expect(ErrorReason(POSIXError(.EEXIST)) == .exists)
        #expect(ErrorReason(URLError(.notConnectedToInternet)) == .offline)
        let broken = #expect(throws: DecodingError.self) { try JSONDecoder().decode([String: Int].self, from: Data("{".utf8)) }
        #expect(ErrorReason(try #require(broken)) == .damaged)
    }

    @Test func folioErrorsSayTheirOwnReason() {
        #expect(ErrorReason(Explained()) == .newerVersion)
        #expect(ErrorReason(ModelError.rule("시험 제목이 비었습니다")) == .message("시험 제목이 비었습니다"))
        #expect(ErrorReason(Described()) == .message("녹음을 시작하지 못했습니다"))
    }

    // Swift 타입의 오류를 그대로 글로 바꾸면 담긴 경로가 화면에 보인다.
    @Test func anUnknownSwiftErrorShowsOnlyItsCode() {
        let reason = ErrorReason(Plain.broke(path: "/Users/me/GIST/2026-3"))
        guard case .unknown(let code) = reason else {
            Issue.record("\(reason)")
            return
        }
        #expect(code.hasSuffix("Plain 0"))
        #expect(!reason.text.contains("/Users"))
    }

    @Test func onlyErrorsTheUserCannotFixAreFaults() {
        #expect(ErrorReason.diskFull.isFault)
        #expect(ErrorReason.unknown(code: "X 1").isFault)
        #expect(!ErrorReason.message("시험 제목이 비었습니다").isFault)
    }

    @Test func theTraceFollowsUnderlyingErrorsInOrder() {
        #expect(ErrorTrace(Self.fullDisk).text == "NSPOSIXErrorDomain 28 < libfssync.VFSFileError 9")
        #expect(ErrorTrace(Self.fullDisk).links.map(\.code) == [28, 9])
    }

    @Test func aTraceStopsAtItsDepthLimit() {
        var error = NSError(domain: "Inner", code: 0)
        for depth in 1...20 { error = NSError(domain: "Outer", code: depth, userInfo: [NSUnderlyingErrorKey: error]) }
        #expect(ErrorTrace(error).links.count == 8)
    }
}
