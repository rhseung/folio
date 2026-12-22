import FolioDomain
import Foundation

// GIST 폴더를 한 번 읽은 결과다. 읽지 못한 값은 nil이고, 받는 쪽은 전에 보이던 값을 그대로 둔다. 빈 값으로 대신 읽으면 다음
// 저장이 실제 파일을 덮어쓴다.
public struct FolderReading: Sendable {
    public var transcript: Transcript?
    public var catalog: Catalog?
    public var settings: Settings?
    // 과목 폴더를 나열하지 못했으면 nil이다.
    public var courses: [Course]?
    // 변경 기록과 그 확인이다. 기록 파일을 하나라도 읽지 못했으면 nil이다.
    public var changes: [LoggedEvent]?
    // 아직 iCloud에 있어 읽지 않은 파일이다. 읽으면 내려받을 때까지 부른 스레드가 멈춘다.
    public var waiting: [URL] = []
    public var failures: [Failure] = []

    public struct Course: Sendable {
        public var store: CourseStore
        // course.json이 아직 iCloud에 있으면 nil이다.
        public var document: StoredDocument<CourseFile>?
        // 기록 파일을 하나라도 읽지 못했으면 nil이다. 읽은 것만 보이면 푼 문제와 넘긴 카드가 줄어든다.
        public var studyEvents: [LoggedEvent]?
        public var conflicts: CourseStore.ConflictCopies
    }

    public struct Failure: Sendable, Equatable {
        // nil이면 과목 폴더 목록이다.
        public var file: String?
        public var reason: ErrorReason
        public var trace: ErrorTrace

        public init(file: String?, error: any Error) {
            self.file = file
            self.reason = ErrorReason(error)
            self.trace = ErrorTrace(error)
        }
    }
}
