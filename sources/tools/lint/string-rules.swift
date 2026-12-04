import SwiftSyntax

extension Rules {
    static var uiString: Rule {
        Rule(
            name: "ui-string",
            advice: "put screen copy in app/resources/Localizable.xcstrings as a key; mark data strings `// strings: data, <why>`"
        ) { code in
            var hits: [Hit] = []
            for file in code.files(under: RepoPath.app) where !isDebugFile(file.path) {
                let marks = file.dataMarks()
                for literal in file.nodes(StringLiteralExprSyntax.self) {
                    let start = literal.positionAfterSkippingLeadingTrivia.utf8Offset
                    if marks.contains(where: { $0.contains(start) }) || file.debugOnly(literal) { continue }
                    let text = literal.plainText
                    if hasHangul(text) || (isScreenCopy(literal) && hasWord(text)) {
                        hits.append(Hit("ui-string", file, file.line(of: literal), "\"\(text)\""))
                    }
                }
            }
            return hits
        }
    }

    // 오류를 그대로 글로 바꾸면 NSError의 userInfo와 파일 경로가 화면에 펼쳐진다. 멈추는 자리의 메시지는 화면에 보이지 않으므로 뺀다.
    static var errorText: Rule {
        Rule(
            name: "error-text",
            advice: "show an error as ErrorReason(error).text, or workspace.explain(error) to also leave a diagnostics report"
        ) { code in
            var hits: [Hit] = []
            for file in code.files(under: RepoPath.app) where !isDebugFile(file.path) {
                for literal in file.nodes(StringLiteralExprSyntax.self) where !file.debugOnly(literal) && !isStopMessage(literal) {
                    for segment in literal.segments {
                        guard let interpolation = segment.as(ExpressionSegmentSyntax.self),
                            interpolation.expressions.count == 1, let only = interpolation.expressions.first,
                            isError(only.expression)
                        else { continue }
                        hits.append(Hit("error-text", file, file.line(of: literal), "\\(error)"))
                    }
                }
                for call in file.nodes(FunctionCallExprSyntax.self) where !file.debugOnly(call) {
                    guard call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text == "String",
                        let argument = call.arguments.first, argument.label?.text == "describing", isError(argument.expression)
                    else { continue }
                    hits.append(Hit("error-text", file, file.line(of: call), "String(describing: error)"))
                }
                for member in file.nodes(MemberAccessExprSyntax.self)
                where member.declName.baseName.text == "localizedDescription" && !file.debugOnly(member) {
                    hits.append(Hit("error-text", file, file.line(of: member), "localizedDescription"))
                }
            }
            return hits
        }
    }

    static func isError(_ expression: ExprSyntax) -> Bool {
        expression.as(DeclReferenceExprSyntax.self)?.baseName.text == "error"
    }

    static let stopCalls: Set = ["fatalError", "preconditionFailure", "assertionFailure", "print"]

    static func isStopMessage(_ literal: StringLiteralExprSyntax) -> Bool {
        guard let call = literal.parent?.parent?.parent?.as(FunctionCallExprSyntax.self),
            let name = call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text
        else { return false }
        return stopCalls.contains(name)
    }

    static var layoutName: Rule {
        Rule(
            name: "layout-name",
            advice: "folder and file names come from FolioDomain's standard-layout.swift (Term, SemesterFolder, CourseFolder)"
        ) { code in
            var hits: [Hit] = []
            for file in code.files(under: RepoPath.app, RepoPath.packages, except: RepoPath.lint)
            where !RepoPath.standardLayout.contains(file.path) && !file.path.hasPrefix(RepoPath.fixtures + "/") {
                for literal in file.nodes(StringLiteralExprSyntax.self) where layoutNames.contains(literal.plainText) {
                    hits.append(Hit("layout-name", file, file.line(of: literal), "\"\(literal.plainText)\""))
                }
            }
            return hits
        }
    }

    static let layoutNames: Set<String> = [
        "Syllabus", "Lectures", "Exercises", "Textbooks", "Inherited", "Assignments", "Exams", "Study", "Notes", "Ink",
        "Recordings", "Archive", ".folio", "_Admin", "_Credited", "course.json", "transcript.json", "catalog.json",
        "settings.json", "moves.jsonl",
    ]

    static let copyViews: Set<String> = [
        "Text", "Button", "Label", "Toggle", "Picker", "Section", "Menu", "TextField", "SecureField", "LabeledContent",
        "GroupBox", "DisclosureGroup", "Link", "NavigationLink", "ContentUnavailableView", "LocalizedStringKey",
    ]
    static let copyModifiers: Set<String> = [
        "help", "navigationTitle", "accessibilityLabel", "accessibilityHint", "alert", "confirmationDialog", "badge",
        "searchable",
    ]

    static func isScreenCopy(_ literal: StringLiteralExprSyntax) -> Bool {
        guard let argument = literal.parent?.as(LabeledExprSyntax.self),
            let arguments = argument.parent?.as(LabeledExprListSyntax.self), arguments.first?.id == argument.id,
            let call = arguments.parent?.as(FunctionCallExprSyntax.self)
        else { return false }
        let label = argument.label?.text
        if let reference = call.calledExpression.as(DeclReferenceExprSyntax.self) {
            let name = reference.baseName.text
            return label == nil ? copyViews.contains(name) : name == "String" && label == "localized"
        }
        if let member = call.calledExpression.as(MemberAccessExprSyntax.self), label == nil {
            let name = member.declName.baseName.text
            return copyViews.contains(name) || copyModifiers.contains(name)
        }
        return false
    }

    static func hasWord(_ text: String) -> Bool {
        var run = 0
        for character in text {
            run = character.isASCII && character.isLetter ? run + 1 : 0
            if run == 2 { return true }
        }
        return false
    }
}
