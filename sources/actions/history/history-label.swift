import FolioDomain
import Foundation

// 문서의 칸 이름을 사용자가 읽는 말로 바꾼다. 액션의 필드는 거의 문서의 칸과 이름이 같고 도움말이 그 칸의 이름으로 시작하므로 그것을
// 읽는다. 표를 따로 두면 필드를 더할 때마다 두 곳을 고쳐야 한다.
public enum HistoryLabel {
    public static func of(_ field: String, command: String) -> String {
        known(field, command: command) ?? String(localized: .historyFieldOther)
    }

    static func known(_ field: String, command: String) -> String? {
        let group = command.split(separator: " ").first.map(String.init) ?? command
        let own = Actions.all.filter { $0.command == command }
        let near = Actions.all.filter { $0.command.hasPrefix(group + " ") }
        for type in own + near {
            if let match = type.spec.fields.first(where: { names(field, $0) }), let label = first(match.help) { return label }
        }
        return nil
    }

    // 문서의 `examId`와 `unitIds`는 액션에서 `exam`과 `units`다. 다른 항목을 가리키지 않는 칸은 이름이 같다.
    static func names(_ field: String, _ spec: FieldSpec) -> Bool {
        guard spec.ref != nil else { return spec.name == field }
        return field == spec.name + "Id" || spec.many && field == spec.name.dropLast() + "Ids"
    }

    // "만점. 예: 100"에서 "만점"만 쓴다.
    static func first(_ help: String) -> String? {
        let text = help.prefix { !".,(:\n".contains($0) }.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }
}
