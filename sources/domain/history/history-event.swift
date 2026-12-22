import FolioCore
import Foundation

// 액션 하나가 바꾼 것의 기록이다. GIST 폴더의 기기별 로그에 한 줄로 남아 모든 기기가 읽는다.
public struct HistoryEvent: LogEvent, Hashable {
    public static let type = "change"

    public var command: String
    // 바꾼 때의 완료 문구다. 지운 항목은 나중에 이름을 찾을 수 없어서 그때 적는다.
    public var title: String
    public var source: HistorySource
    // 바꾼 기기의 종류("iPhone", "Mac")다. 기기 ID만으로는 사용자가 알아보지 못한다.
    public var machine: String?
    public var course: UUID?
    public var edits: [HistoryEdit]
    // 문서와 함께 파일도 쓰거나 옮겼다. 문서만 되돌리면 파일이 주인 없이 남으므로 이 기록으로 되돌리지 않는다.
    public var files: Bool?
    // 되돌리기가 남긴 줄이면 되돌린 기록의 ID다.
    public var undoes: UUID?

    public init(
        command: String, title: String, source: HistorySource, machine: String? = nil, course: UUID? = nil, edits: [HistoryEdit],
        files: Bool? = nil, undoes: UUID? = nil
    ) {
        self.command = command
        self.title = title
        self.source = source
        self.machine = machine
        self.course = course
        self.edits = edits
        self.files = files
        self.undoes = undoes
    }
}
