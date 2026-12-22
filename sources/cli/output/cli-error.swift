import FolioActions
import FolioDomain
import FolioStorage
import Foundation

struct CLIError: Error {
    var exit: Exit
    var message: String
    var candidates: [String] = []
    var hints: [String] = []
}

extension CLIError {
    // 실행 중이던 `folio mcp`는 CLI가 업데이트되어 실행 파일이 바뀌면 macOS에서 폴더 권한을 잃을 수 있다. `--json`과 MCP의 결과에는
    // 힌트가 실리지 않으므로 할 일을 문구에 넣는다.
    init(unexpected error: any Error) {
        let denied = ErrorReason(error) == .noPermission
        self.init(exit: .unexpected, message: denied ? String(localized: .cliNoPermission) : String(describing: error))
    }

    init(_ e: ResolveError) {
        let exit: Exit =
            switch e.kind {
            case .notFound: .notFound
            case .usage: .usage
            case .rule: .rule
            }
        self.init(exit: exit, message: e.message, candidates: e.candidates, hints: e.hints)
    }
}
