import ArgumentParser
import FolioActions
import FolioDomain
import Foundation

extension NoteCommand {
    struct Format: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: String(localized: .noteFormatAbstract))
        @OptionGroup var g: GlobalOptions

        // GIST 폴더가 없어도 기본 설정으로 안내한다. 노트를 쓰기 전에 형식부터 보는 에이전트가 있기 때문이다.
        func run() throws {
            guard let ctx = try? CLI.context(g) else { return say(NoteWritingGuide.text(for: nil)) }
            try show(FolioActions.NoteFormatGuide(), g, ctx: ctx)
        }
    }
}
