import FolioCore
import FolioDomain
import Foundation

extension Transcript: StoredModel {
    public static let schemaVersion = 2
    public static let migrations: [Int: @Sendable (inout JSONValue) throws -> Void] = [1: unfileCourses]

    static func unfileCourses(_ raw: inout JSONValue) throws {
        let courses = raw["courses"]
        raw["courses"] = nil
        if case .array(let items)? = courses, !items.isEmpty { raw["unfiledCourses"] = .array(items) }
    }
}

extension CourseFile: StoredModel {
    public static let schemaVersion = 11
    public static let migrations: [Int: @Sendable (inout JSONValue) throws -> Void] = [
        1: dropSessionKind, 2: dropSessionIndex, 3: dropExamKind, 4: splitRolesByOrigin, 5: keepNoteLinksOnSessions, 6: spellOutRepeats,
        7: identifyThenKeepOnlyEditedLinks, 8: identifyProblems, 9: keepOnlyWrittenPlanItems, 10: keepProblemsUnsorted,
    ]

    // v11은 정리 노트의 문제집을 더한다: 문제집(`booklets`), 문제의 종류(`kind`), 정리 묶음의 노트(`noteId`)와 출처 `note`.
    // 모두 새 칸이라 옮길 값이 없다. 이미 뽑아 둔 문제는 종류를 적지 않은 채로 두어 `Problem.bookletKind`가 글로 어림하게 한다.
    // 여기서 어림을 적어 버리면 어림 규칙을 고쳐도 예전 문제가 따라오지 않는다. 버전은 올린다. 예전 빌드가 모르는 출처를 읽다가
    // 과목을 열지 못하는 대신, 새 버전의 파일이라고 알리게 하기 위해서다.
    static func keepProblemsUnsorted(_ raw: inout JSONValue) throws {}

    // 계획의 단위가 단원에서 정리 노트로 바뀌었다. 앱이 놓은 예전 항목(단원, 문제 묶음, 섞어 풀기, 오답)은 새 규칙으로 다시 놓으므로
    // 지우고, 사용자가 쓴 할 일만 대상 없는 항목으로 남긴다. 예전 기준도 지워 다음에 열 때 새로 놓게 한다.
    static func keepOnlyWrittenPlanItems(_ raw: inout JSONValue) throws {
        guard case .array(var exams)? = raw["exams"] else { return }
        for e in exams.indices {
            exams[e]["planBasis"] = nil
            exams[e]["planDay"] = nil
            guard case .array(let plan)? = exams[e]["plan"] else { continue }
            exams[e]["plan"] = .array(
                plan.compactMap { old in
                    guard case .string(let title)? = old["title"], !title.trimmingCharacters(in: .whitespaces).isEmpty,
                        old["removed"] != .bool(true)
                    else { return nil }
                    var item = old
                    item["target"] = .object(["kind": .string("custom")])
                    item["edited"] = .bool(true)
                    item["carried"] = nil
                    item["pages"] = nil
                    return item
                })
        }
        raw["exams"] = .array(exams)
    }

    // main의 v7 마이그레이션(`keepOnlyEditedLinks`)은 지금 모델로 파일을 읽는다. 예전 계획 항목의 종류("quiz", "unit")와
    // 예전 기준은 지금 모델로 읽히지 않으므로 문제와 계획을 먼저 지금 모양으로 바꾼다. 뒤 버전의 마이그레이션이 같은 일을
    // 다시 하므로 `identifyProblems`와 `keepOnlyWrittenPlanItems`는 두 번 돌아도 같은 결과를 내야 한다.
    static func identifyThenKeepOnlyEditedLinks(_ raw: inout JSONValue) throws {
        try identifyProblems(&raw)
        try keepOnlyWrittenPlanItems(&raw)
        try keepOnlyEditedLinks(&raw)
    }

    // v7 문제에는 id가 없어 풀이 기록이 문제를 가리킬 수 없다. 저장하기 전에 다시 읽어도 같은 문제가 나와야 하므로 id를
    // 묶음 id와 순서에서 만든다. 예전 계획 항목은 사용자가 쓴 것이라 고친 항목으로 남겨 다시 짜도 지워지지 않게 한다.
    static func identifyProblems(_ raw: inout JSONValue) throws {
        if case .array(var sets)? = raw["problemSets"] {
            for s in sets.indices {
                if sets[s]["source"] == nil { sets[s]["source"] = .string(ProblemSource.exercise.rawValue) }
                guard case .string(let setText)? = sets[s]["id"], let setId = UUID(uuidString: setText),
                    case .array(var problems)? = sets[s]["problems"]
                else { continue }
                for p in problems.indices where problems[p]["id"] == nil {
                    problems[p]["id"] = .string(problemID(setId, p).uuidString)
                }
                sets[s]["problems"] = .array(problems)
            }
            raw["problemSets"] = .array(sets)
        }
        guard case .array(var exams)? = raw["exams"] else { return }
        for e in exams.indices {
            guard case .array(var plan)? = exams[e]["plan"] else { continue }
            for i in plan.indices {
                let old = plan[i]["target"]
                // 이미 바꾼 항목은 그대로 둔다. "unit"은 예전과 그때 이름이 같아 다시 바꿔도 같은 값이 된다. 종류 이름은 v9의
                // 것이라 지금 모델에서 읽지 않고 그대로 적는다.
                if case .string(let name)? = old?["kind"], Self.v9PlanKinds.contains(name), plan[i]["edited"] == .bool(true) {
                    continue
                }
                let kind: String =
                    switch old?["kind"] {
                    case .string("unit")?, .string("quiz")?: "unit"
                    case .string("problem_set")?: "problems"
                    default: "custom"
                    }
                var target: [String: JSONValue] = ["kind": .string(kind)]
                if kind != "custom", let id = old?["id"] { target["id"] = id }
                plan[i]["target"] = .object(target)
                plan[i]["edited"] = .bool(true)
            }
            exams[e]["plan"] = .array(plan)
        }
        raw["exams"] = .array(exams)
    }

    static let v9PlanKinds: Set<String> = ["problems", "mixed", "mock", "wrong", "custom"]

    static func problemID(_ set: UUID, _ index: Int) -> UUID {
        var bytes = set.uuid
        bytes.14 ^= UInt8(truncatingIfNeeded: index >> 8) ^ 0xA5
        bytes.15 ^= UInt8(truncatingIfNeeded: index)
        return UUID(uuid: bytes)
    }

    // 회차의 단원과 시험 범위를 저장하지 않고 계산하게 되면서, 저장된 연결을 계산값과 비교해 차이만 남긴다. 계산값에
    // 없는 단원은 더한 단원, 계산값에만 있는 단원은 뺀 단원이 되므로 화면에 보이는 연결은 그대로다. 단원 쪽의 짝
    // (`sessionIds`, `examIds`)도 함께 읽는다. 짝 규칙이 생기기 전 파일에는 한쪽에만 적힌 연결이 있다.
    static func keepOnlyEditedLinks(_ raw: inout JSONValue) throws {
        func ids(_ value: JSONValue?) -> [UUID] {
            guard case .array(let items)? = value else { return [] }
            return items.compactMap { if case .string(let s) = $0 { UUID(uuidString: s) } else { nil } }
        }
        func id(_ value: JSONValue?) -> UUID? { if case .string(let s)? = value { UUID(uuidString: s) } else { nil } }
        var sessions: [JSONValue] = if case .array(let a)? = raw["sessions"] { a } else { [] }
        var units: [JSONValue] = if case .array(let a)? = raw["units"] { a } else { [] }
        var exams: [JSONValue] = if case .array(let a)? = raw["exams"] { a } else { [] }

        var sessionUnits: [UUID: Set<UUID>] = [:]
        var examUnits: [UUID: Set<UUID>] = [:]
        for s in sessions { if let sid = id(s["id"]) { sessionUnits[sid, default: []].formUnion(ids(s["unitIds"])) } }
        for e in exams { if let eid = id(e["id"]) { examUnits[eid, default: []].formUnion(ids(e["scopeUnitIds"])) } }
        for u in units {
            guard let uid = id(u["id"]) else { continue }
            for sid in ids(u["sessionIds"]) { sessionUnits[sid, default: []].insert(uid) }
            for eid in ids(u["examIds"]) { examUnits[eid, default: []].insert(uid) }
        }
        for i in sessions.indices { sessions[i]["unitIds"] = nil }
        for i in units.indices {
            units[i]["sessionIds"] = nil
            units[i]["examIds"] = nil
        }
        for i in exams.indices { exams[i]["scopeUnitIds"] = nil }
        if raw["sessions"] != nil { raw["sessions"] = .array(sessions) }
        if raw["units"] != nil { raw["units"] = .array(units) }
        if raw["exams"] != nil { raw["exams"] = .array(exams) }

        var file = try JSONFormat.decoder.decode(CourseFile.self, from: JSONFormat.encoder.encode(raw))
        // 시험 범위의 계산값은 회차의 단원을 읽으므로 회차를 먼저 맞춘다. 앞 마이그레이션(`dropSessionKind`)이 이
        // 모양으로 이미 더한 실험 단원도 지킨다. 빈 연결은 고른 적이 없다는 뜻이라 계산값을 모두 뺀 단원으로 옮기지
        // 않고 계산값 그대로 둔다. `ExamAdd`도 빈 범위를 같은 뜻으로 읽는다.
        for s in file.sessions {
            let stored = sessionUnits[s.id, default: []].union(s.addedUnitIds)
            if !stored.isEmpty { file.setUnits(Array(stored), session: s.id) }
        }
        for e in file.exams {
            let stored = examUnits[e.id, default: []].union(e.addedScopeUnitIds)
            if !stored.isEmpty { file.setScope(Array(stored), exam: e.id) }
        }
        let encoded = try JSONFormat.decoder.decode(JSONValue.self, from: JSONFormat.encoder.encode(file))
        raw = JSONValue.preservingUnknownKeys(old: raw, new: encoded, model: file)
    }

    static func spellOutRepeats(_ raw: inout JSONValue) throws {
        guard case .array(var assignments)? = raw["assignments"] else { return }
        for i in assignments.indices {
            guard case .string(let text)? = assignments[i]["repeats"] else { continue }
            assignments[i]["repeats"] =
                AssignmentRepeat(text: text).map { r in
                    .object([
                        "every": .number(Double(r.every)), "unit": .string(r.unit.rawValue),
                        "weekdays": .array(r.weekdays.map { .number(Double($0)) }),
                    ])
                } ?? nil
        }
        raw["assignments"] = .array(assignments)
    }

    static func keepNoteLinksOnSessions(_ raw: inout JSONValue) throws {
        func id(_ value: JSONValue?) -> UUID? { if case .string(let s)? = value { UUID(uuidString: s) } else { nil } }
        let slots = [("roughNoteId", "rough"), ("reviewNoteId", "review")]
        var sessions: [JSONValue] = if case .array(let a)? = raw["sessions"] { a } else { [] }
        var notes: [JSONValue] = if case .array(let a)? = raw["notes"] { a } else { [] }
        var kindOf: [UUID: String] = [:]
        let kept: Set<String> = [NoteKind.unit.rawValue, NoteKind.examSummary.rawValue]
        let ownUnits = Set(
            notes.compactMap { n -> UUID? in
                guard case .string(let kind)? = n["kind"], kept.contains(kind) else { return nil }
                return id(n["id"])
            })

        for i in sessions.indices {
            for (key, kind) in slots {
                guard let note = id(sessions[i][key]) else { continue }
                if kindOf[note] == nil && !ownUnits.contains(note) {
                    kindOf[note] = kind
                } else {
                    sessions[i][key] = nil
                    if key == "reviewNoteId" { sessions[i]["reviewNoteDraft"] = nil }
                }
            }
        }
        for n in notes.indices {
            guard let note = id(notes[n]["id"]), kindOf[note] == nil, let session = id(notes[n]["sessionId"]),
                case .string(let kind)? = notes[n]["kind"], let (key, _) = slots.first(where: { $0.1 == kind }),
                let s = sessions.firstIndex(where: { id($0["id"]) == session }), id(sessions[s][key]) == nil
            else { continue }
            sessions[s][key] = .string(note.uuidString)
            kindOf[note] = kind
        }
        for n in notes.indices {
            if let note = id(notes[n]["id"]), let kind = kindOf[note] { notes[n]["kind"] = .string(kind) }
            if notes[n]["kind"] != .string(NoteKind.unit.rawValue) { notes[n]["unitIds"] = .array([]) }
            notes[n]["sessionId"] = nil
        }
        if raw["sessions"] != nil { raw["sessions"] = .array(sessions) }
        if raw["notes"] != nil { raw["notes"] = .array(notes) }
    }

    static func splitRolesByOrigin(_ raw: inout JSONValue) throws {
        guard case .array(var materials)? = raw["materials"] else { return }
        for i in materials.indices {
            if case .string(let role)? = materials[i]["role"], let renamed = MaterialRole.legacy[role] {
                materials[i]["role"] = .string(renamed.rawValue)
            }
            if materials[i]["examIds"] == nil { materials[i]["examIds"] = .array([]) }
        }
        raw["materials"] = .array(materials)
    }

    static func dropExamKind(_ raw: inout JSONValue) throws {
        guard case .array(var exams)? = raw["exams"] else { return }
        var quizzes = 0
        var unnamed: [Int] = []
        for i in exams.indices {
            let kind = exams[i]["kind"]
            exams[i]["kind"] = nil
            if kind == .string("quiz") { quizzes += 1 }
            let title = exams[i]["title"].flatMap { if case .string(let t) = $0 { t } else { nil } } ?? ""
            let named = StandardLayout.isExamFolderName(title)
            let byKind: String? =
                switch kind {
                case .string("midterm"): StandardLayout.midtermFolder
                case .string("final"): StandardLayout.finalFolder
                case .string("quiz"): StandardLayout.quizFolderPrefix + "\(quizzes)"
                default: nil
                }
            if let folder = named ? title : byKind {
                exams[i]["folder"] = .string(folder)
                if title.isEmpty { exams[i]["title"] = .string(folder) }
            } else {
                unnamed.append(i)
            }
        }
        var taken = Set(exams.compactMap { e in e["folder"].flatMap { if case .string(let f) = $0 { f } else { nil } } })
        for i in unnamed {
            let title = exams[i]["title"].flatMap { if case .string(let t) = $0 { t } else { nil } } ?? ""
            let folder = MaterialIntake.examFolder(title: title, taken: taken)
            taken.insert(folder)
            exams[i]["folder"] = .string(folder)
            if title.isEmpty { exams[i]["title"] = .string(folder) }
        }
        raw["exams"] = .array(exams)
    }

    static func dropSessionIndex(_ raw: inout JSONValue) throws {
        guard case .array(var sessions)? = raw["sessions"] else { return }
        for i in sessions.indices { sessions[i]["index"] = nil }
        raw["sessions"] = .array(sessions)
    }

    static func dropSessionKind(_ raw: inout JSONValue) throws {
        guard case .array(var sessions)? = raw["sessions"] else { return }
        var labs: [(index: Int, number: Int)] = []
        for i in sessions.indices {
            let kind = sessions[i]["kind"]
            let number = sessions[i]["lab"]
            sessions[i]["kind"] = nil
            sessions[i]["lab"] = nil
            switch kind {
            case .string("cancelled"): sessions[i]["cancelled"] = .bool(true)
            case .string("recitation"):
                if sessions[i]["topic"] == .string("") { sessions[i]["topic"] = .string("리시테이션") }
            // 번호 없는 실험은 이미 연결한 단원만 지킨다. 실험들 사이의 순서로 번호를 짐작했더니 실제 회차가 엉뚱한 실험에
            // 연결되었다.
            case .string("lab"):
                if case .number(let n)? = number { labs.append((i, Int(n))) }
            default: break
            }
        }
        raw["sessions"] = .array(sessions)
        guard !labs.isEmpty else { return }

        var file = try JSONFormat.decoder.decode(CourseFile.self, from: JSONFormat.encoder.encode(raw))
        let topic = { (i: Int) -> String in if case .string(let t)? = sessions[i]["topic"] { t } else { "" } }
        for lab in labs.map({ (session: file.sessions[$0.index], topic: topic($0.index), number: $0.number) })
            .sorted(by: { ($0.number, $0.session.date) < ($1.number, $1.session.date) })
        {
            let s = lab.session
            file.linkLab(lab.number, session: s.id, experiment: lab.topic, id: derivedID(s.id), device: s.updatedBy, at: s.updatedAt)
        }
        let encoded = try JSONFormat.decoder.decode(JSONValue.self, from: JSONFormat.encoder.encode(file))
        raw = JSONValue.preservingUnknownKeys(old: raw, new: encoded, model: file)
    }

    // 저장하기 전에 v1 파일을 다시 읽어도 같은 단원이 나와야 하므로, id를 첫 실험 회차의 id에서 만든다.
    static func derivedID(_ id: UUID) -> UUID {
        var bytes = id.uuid
        bytes.15 ^= 0x5A
        return UUID(uuid: bytes)
    }
}

extension Catalog: StoredModel {
    public static let schemaVersion = 1
}

extension Settings: StoredModel {
    public static let schemaVersion = 2
    public static let migrations: [Int: @Sendable (inout JSONValue) throws -> Void] = [1: groupNotifications]

    // 알림 종류마다 따로 있던 켜기와 시각 칸(`examMorning`, `examMorningMinute`)을 종류 하나의 객체로 모은다. 예전 칸 이름은 이
    // 마이그레이션이 읽는 파일 형식이라 종류 이름에서 만들지 않고 그대로 적는다.
    static func groupNotifications(_ raw: inout JSONValue) throws {
        guard case .object(var old)? = raw["notifications"] else { return }
        let moves = [
            ("assignmentDue", "assignmentDue", "on"), ("assignmentLeadHours", "assignmentDue", "leadHours"),
            ("examDayBefore", "examDayBefore", "on"), ("examDayBeforeMinute", "examDayBefore", "minute"),
            ("examMorning", "examMorning", "on"), ("examMorningMinute", "examMorning", "minute"),
            ("dailyReview", "dailyReview", "on"), ("dailyReviewMinute", "dailyReview", "minute"),
            ("attendance", "attendance", "on"),
        ]
        var grouped: [String: [String: JSONValue]] = [:]
        for (from, kind, field) in moves {
            if let value = old.removeValue(forKey: from) { grouped[kind, default: [:]][field] = value }
        }
        for (kind, fields) in grouped { old[kind] = .object(fields) }
        raw["notifications"] = .object(old)
    }
}

extension CardFile: StoredModel {
    public static let schemaVersion = 3
    // v3은 객관식 카드(`choice`, 보기와 정답)를 더했다. v2 파일은 그대로 읽히고, 버전을 올린 것은 객관식 형식을 모르는 예전 앱이
    // 이 파일을 읽다 실패하지 않고 새 버전의 파일로 알아보게 하려는 것이다.
    public static let migrations: [Int: @Sendable (inout JSONValue) throws -> Void] = [1: markFlipCards, 2: { _ in }]

    // 카드에 형식(앞뒤, 참·거짓)이 생겼다. v1의 카드는 모두 앞뒤 카드다. 형식 이름은 v2의 것이라 지금 모델에서 읽지 않고 그대로 적는다.
    static func markFlipCards(_ raw: inout JSONValue) throws {
        guard case .array(var cards)? = raw["cards"] else { return }
        for i in cards.indices where cards[i]["kind"] == nil { cards[i]["kind"] = .string("flip") }
        raw["cards"] = .array(cards)
    }
}

public struct StoredDocument<Model: StoredModel> {
    public var model: Model
    public let fileVersion: Int
    let raw: JSONValue?

    static var versionKey: String { "schemaVersion" }

    public init(new model: Model) {
        self.model = model
        self.fileVersion = Model.schemaVersion
        self.raw = nil
    }

    public var isReadOnly: Bool { fileVersion > Model.schemaVersion }

    public static func read(from url: URL) throws -> Self {
        try decode(CoordinatedFile.read(url), url: url)
    }

    // `fileExists`는 접근이 거부되어도 false라서 이것으로 새 폴더를 가리면 권한 오류가 빈 문서로 읽힌다.
    public static func read(from url: URL, orNew model: @autoclosure () -> Model) throws -> Self {
        do { _ = try FileManager.default.attributesOfItem(atPath: url.path) } catch let error where ErrorReason(error) == .missing {
            return Self(new: model())
        }
        return try read(from: url)
    }

    // `JSONDecoder`로 `JSONValue`를 읽는 길은 노드마다 오류를 만들어 느리다(`JSONValue(json:)`). 1MB 과목 파일에서 읽기 하나가
    // 62ms였고 그중 38ms가 이 길이었다. 그래서 원문은 `JSONSerialization`으로 읽고, 옮길 것이 없으면 모델을 원문 바이트에서
    // 바로 읽는다.
    static func decode(_ data: Data, url: URL) throws -> Self {
        var raw = try JSONValue(json: data)
        guard case .number(let v)? = raw[versionKey] else { throw StorageError.missingSchemaVersion(url) }
        var version = Int(v)
        let fileVersion = version
        while version < Model.schemaVersion {
            guard let migrate = Model.migrations[version] else { throw StorageError.missingMigration(from: version, url) }
            try migrate(&raw)
            version += 1
        }
        let source = fileVersion < Model.schemaVersion ? try JSONFormat.encoder.encode(raw) : data
        let model = try JSONFormat.decoder.decode(Model.self, from: source)
        return Self(model: model, fileVersion: fileVersion, raw: raw)
    }

    private init(model: Model, fileVersion: Int, raw: JSONValue) {
        self.model = model
        self.fileVersion = fileVersion
        self.raw = raw
    }

    public func write(to url: URL) throws {
        guard !isReadOnly else {
            throw StorageError.newerSchema(found: fileVersion, supported: Model.schemaVersion, url)
        }
        try CoordinatedFile.write(encoded(), to: url)
    }

    func encoded() throws -> Data {
        var merged = try written()
        merged[Self.versionKey] = .number(Double(Model.schemaVersion))
        return try JSONFormat.encoder.encode(merged)
    }

    // 쓸 내용이다. 모르는 칸을 지키는 합치기(`preservingUnknownKeys`)는 모델 전체를 `Mirror`로 훑어 1MB 과목 파일에서 수십
    // ms가 걸린다. 원문에 새 값에 없는 칸이 하나도 없으면 지킬 것이 없으므로 합치지 않는다.
    func written() throws -> JSONValue {
        let encoded = try JSONValue(json: JSONFormat.encoder.encode(model))
        guard var old = raw else { return encoded }
        // 버전은 모델의 칸이 아니라 `encoded()`가 다시 적는다.
        old[Self.versionKey] = nil
        guard JSONValue.mayHoldUnknownKeys(old: old, new: encoded) else { return encoded }
        return JSONValue.preservingUnknownKeys(old: old, new: encoded, model: model)
    }
}

extension StoredDocument: Sendable where Model: Sendable {}
