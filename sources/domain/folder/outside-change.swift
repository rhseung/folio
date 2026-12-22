import Foundation

// 앱이 쓰지 않은 파일 변경(다른 기기의 iCloud 동기화, `folio` CLI)이 열린 화면에 다시 읽게 하는 것이다. 비어 있으면 다시
// 읽을 것이 없다.
public struct OutsideChange: OptionSet, Sendable, Hashable {
    public let rawValue: Int

    public init(rawValue: Int) { self.rawValue = rawValue }

    // 과목 목록과 문서(`course.json`, `transcript.json`, `catalog.json`, `settings.json`), 공부 기록, 변경 기록이다.
    public static let folder = OutsideChange(rawValue: 1 << 0)
    public static let notes = OutsideChange(rawValue: 1 << 1)
    public static let study = OutsideChange(rawValue: 1 << 2)

    // GIST 폴더 기준 경로를 받는다. 항목이 생기거나 없어진 폴더도 같은 꼴의 경로로 온다.
    public init(path: String) {
        let parts = path.split(separator: "/").map(String.init)
        guard !parts.contains(where: Self.isNoise) else {
            self = []
            return
        }
        guard let first = parts.first else {
            self = .folder
            return
        }
        if first == StandardLayout.metadataFolder {
            let shared = [StandardLayout.transcriptFile, StandardLayout.catalogFile, StandardLayout.settingsFile]
            self = parts.count == 1 || parts[1] == StandardLayout.logsFolder || parts.count == 2 && shared.contains(parts[1]) ? .folder : []
        } else if SemesterFolder(name: first) != nil {
            self = parts.count == 1 ? .folder : parts[1] == StandardLayout.adminFolder ? [] : Self.inCourse(parts.dropFirst(2))
        } else if first == StandardLayout.creditedFolder {
            self = parts.count <= 2 ? .folder : Self.inCourse(parts.dropFirst(3))
        } else {
            self = []
        }
    }

    private static func inCourse(_ parts: ArraySlice<String>) -> OutsideChange {
        guard let top = parts.first else { return .folder }
        switch top {
        case StandardLayout.metadataFolder:
            guard let kind = parts.dropFirst().first else { return .folder }
            switch kind {
            case StandardLayout.courseFile, StandardLayout.logsFolder: return .folder
            case StandardLayout.cardsFolder, StandardLayout.draftsFolder: return .study
            case StandardLayout.widgetsFolder: return .notes
            // 대화, 문제 그림, 이동 기록은 여는 화면이 그때 읽는다.
            default: return []
            }
        case CourseFolder.notes.rawValue: return .notes
        // 녹음 목록은 course.json에 있고, 받아쓰기는 플레이어가 받아쓰기가 끝날 때 읽는다.
        case CourseFolder.recordings.rawValue, CourseFolder.ink.rawValue: return []
        // 열린 텍스트 편집기는 `notesRevision`이 바뀔 때 디스크와 비교한다. PDF와 그림은 열 때만 읽는다.
        default: return MaterialFormat(path: parts.last ?? top).isText ? .notes : []
        }
    }

    // 원자적 쓰기는 실제 이름보다 먼저 `a.md.sb-0080a2ab-KbBWR7` 같은 임시 이름을 알린다(macOS 27의 file presenter에서 확인했다).
    // 코드 과제의 빌드 폴더와 `.git`은 한 번에 파일 수천 개가 바뀐다.
    static func isNoise(_ name: String) -> Bool {
        if name == StandardLayout.metadataFolder { return false }
        let suffix = (name as NSString).pathExtension.lowercased()
        return name.hasPrefix(".") || name.hasSuffix("~") || suffix.hasPrefix(safeSavePrefix) || temporarySuffixes.contains(suffix)
            || IndexRules.isIgnoredFile(name) || IndexRules.codeProjectMarkers.contains(name)
    }

    static let safeSavePrefix = "sb-"
    static let temporarySuffixes: Set<String> = ["tmp", "swp", "part", "download", "crdownload"]
}
