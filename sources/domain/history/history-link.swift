import FolioCore
import Foundation

extension HistoryEvent {
    // 바뀐 것을 볼 수 있는 자리다. 점수는 제 화면이 없어 그 시험으로, 시험이 없으면 과목의 성적으로 간다. 지워진 항목인지는
    // 여는 쪽이 본다.
    public var link: AppLink? {
        guard let edit = edits.first(where: { $0.reorders != true }) ?? edits.first else { return nil }
        guard let course = edit.document.course else { return nil }
        let items: [String: AppLink.Kind] = [  // strings: data, course.json keys
            "sessions": .session, "units": .unit, "notes": .note, "materials": .material, "assignments": .assignment, "exams": .exam,
            "problemSets": .problemSet, "recordings": .recording, "cards": .card,
        ]
        let pages: [String: AppLink.CoursePage] = [  // strings: data, course.json keys
            "scores": .grades, "components": .grades, "policy": .grades, "attendance": .sessions, "booklets": .problems,
        ]
        guard let section = edit.path.first else { return .course(course) }
        if section == "scores", let exam = (edit.after ?? edit.before)?["examId"], case .string(let text) = exam,  // strings: data, key
            let id = UUID(uuidString: text)
        {
            return AppLink(.exam, id)
        }
        if let kind = items[section], edit.path.count > 1, let id = UUID(uuidString: edit.path[1]) { return AppLink(kind, id) }
        return .course(course, page: pages[section])
    }

    // 점수를 추가하거나 고쳤으면 그 점수다. 성적이므로 그리는 쪽이 성적 잠금을 따른다.
    public var score: String? {
        let scores = edits.filter { $0.path.first == "scores" }  // strings: data, course.json key
        let edit = scores.first { $0.field == nil || $0.field == "score" }  // strings: data, course.json key
        guard scores.count <= 2, let edit else { return nil }
        func number(_ value: JSONValue?) -> String? {
            guard case .number(let n)? = value else { return nil }
            return n.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
        }
        if edit.field != nil {
            guard let old = number(edit.before), let new = number(edit.after) else { return nil }
            return "\(old) → \(new)"
        }
        guard let score = number(edit.after?["score"]), let max = number(edit.after?["max"]) else { return nil }  // strings: data, keys
        return "\(score) / \(max)"
    }

    // 행의 "바꾼 곳"이다. 사용자가 직접 바꿨으면 어느 기기인지, Claude나 터미널이면 그 이름이다.
    public var place: String { source == .app ? machine ?? source.text : source.text }
}
