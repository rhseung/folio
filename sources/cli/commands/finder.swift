import ArgumentParser
import FolioActions
import FolioIndex
import Foundation

enum Finder {
    struct Entry {
        var path: [String]
        var abstract: String
        var help: String
        var examples: [String]
    }

    struct Match: Encodable {
        var command: String
        var abstract: String
        var options: [String]
        var examples: [String]
        var score: Double
    }

    static let phrases: [String: [String]] = written.merging(
        (Actions.all.map { ($0.spec.command, $0.spec.phrases) } + Queries.all.map { ($0.spec.command, $0.spec.phrases) })
            .filter { !$0.1.isEmpty },
        uniquingKeysWith: { a, b in a + b.filter { !a.contains($0) } })

    private static let written: [String: [String]] = [
        "add": ["빠른 추가", "한 줄로 추가", "금요일까지 과제", "말로 과제 추가"],
        "session rm": ["수업 지우기", "회차 삭제"],
        "unit move": ["단원 순서", "단원 옮기기", "하위 단원으로"],
        "exam scope": ["시험 범위", "범위 넣기", "출제 범위"],
        "exam plan rm": ["공부 계획 삭제", "계획에서 빼기"],
        "exam plan-check": ["계획 끝냈", "계획 다 했", "계획 완료", "공부 다 함", "계획 체크"],
        "component move": ["항목 순서"],
        "component policy": ["최저 점수 빼기", "하나 빼", "최저 점수 제외", "결석 감점", "성적 규칙", "드롭"],
        "requirement check": ["분류 확인", "졸업 요건 점검"],
        "unlock": ["성적 보이게", "성적 보여", "성적 보기", "성적 잠금 풀기", "가린 성적"], "lock": ["성적 숨기기", "성적 가리기"],
        "note figure render": ["그림 그려 보기", "SVG 미리 보기", "다크 모드로 보기"],
        "note widget render": ["위젯 그려 보기", "위젯 미리 보기", "위젯 오류"],
        "link": ["링크 만들기", "링크 복사", "앱 링크", "folio 링크", "주소"], "open": ["앱에서 열기", "앱으로 열기", "화면 열기"],
        "settings show": ["설정 보기"],
        "check": ["폴더 검사", "구조 확인", "문제 있나"], "cleanup plan": ["폴더 정리", "파일 정리 계획"],
        "actions": ["액션 목록", "커버리지 검사"], "run": ["JSON 입력으로 실행", "에이전트 실행"], "mcp": ["MCP 서버", "MCP 도구", "Claude 데스크톱에 연결"],
        "skill": ["에이전트 스킬", "스킬 설치"], "completion": ["자동 완성", "탭 완성"],
    ]

    static let allEntries = entries()

    static func entries(_ type: ParsableCommand.Type = Folio.self, path: [String] = []) -> [Entry] {
        let config = type.configuration
        // key path 대신 클로저를 쓴다. 이 메타타입의 key path는 컴파일러(SILGen)를 멈추게 한다.
        let subs = config.subcommands + config.groupedSubcommands.flatMap { $0.subcommands }
        if subs.isEmpty {
            let help = Folio.helpMessage(for: type)
            let examples = config.discussion.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.hasPrefix("folio ") }.map { $0.replacing(/\s{2,}\S.*$/, with: "") }
            return [Entry(path: path, abstract: config.abstract, help: help, examples: examples)]
        }
        var seen: Set<String> = []
        return subs.filter { seen.insert($0._commandName).inserted }.flatMap { entries($0, path: path + [$0._commandName]) }
    }

    static func find(_ request: String, limit: Int = 5) -> [Match] {
        let asked = CommandFinder.request(request, synonyms: ToolCatalog.synonyms)
        let (words, terms) = (asked.words, asked.terms)
        let entries = allEntries
        let ranked = CommandFinder.rank(
            asked,
            in: entries.map { e in
                let path = e.path.joined(separator: " ")
                return CommandFinder.Entry(
                    path: path, abstract: e.abstract, phrases: (phrases[path] ?? []).joined(separator: " · "),
                    body: e.help + "\n" + e.examples.joined(separator: "\n"))
            }, limit: limit)
        return ranked.map { i, s in
            let e = entries[i]
            var options: [String] = []
            for line in e.help.split(separator: "\n") where line.trimmingCharacters(in: .whitespaces).hasPrefix("-") {
                let l = line.lowercased()
                guard words.contains(where: { $0.count >= 2 && l.contains($0) }) || terms.contains(where: { l.contains("--\($0)") }) else {
                    continue
                }
                let option = line.trimmingCharacters(in: .whitespaces).replacing(/\s{2,}/, with: "  ")
                if !options.contains(option) { options.append(option) }
            }
            return Match(
                command: (["folio"] + e.path).joined(separator: " "), abstract: e.abstract, options: Array(options.prefix(3)),
                examples: Array(e.examples.prefix(2)), score: (-s * 100).rounded() / 100)
        }
    }

    static func print(_ request: String, json: Bool) throws {
        let matches = find(request)
        if json { return try printJSON(matches) }
        guard !matches.isEmpty else {
            warn("✗".styled(.red) + " " + ToolCatalog.noMatch(request))
            warn(String(localized: .finderNoMatchHint).styled(.dim))
            throw ExitCode(Exit.notFound.rawValue)
        }
        say(String(localized: .finderMatches(request)).styled(.bold))
        for m in matches {
            say("")
            say("  " + m.command.styled(.bold) + "  " + m.abstract.styled(.dim))
            for o in m.options { say("      " + o) }
            for x in m.examples { say("      " + x.styled(.green)) }
        }
        say("")
        say(String(localized: .finderMore).styled(.dim))
    }
}
