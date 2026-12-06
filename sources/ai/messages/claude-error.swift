import FolioCore
import FolioDomain
import Foundation

public enum ClaudeError: Error, Equatable {
    case missingAPIKey
    case http(status: Int, body: String)
    // `claude`가 HTTP 응답 없이 실패했다. `exit`은 프로세스의 종료 코드이고 HTTP 상태가 아니다.
    case cli(exit: Int32, message: String)
    case signedOut
    case refused
    case truncated
    case invalidOutput(String)
    // 콘솔에서 정한 월 지출 한도에 닿았다. 다시 보내도 한도를 올리기 전에는 거절되므로 기다리지 않는다.
    case spendLimit
    // 이 작업에 쓸 모델을 고르지 않았다. 앱은 모델을 대신 정하지 않는다.
    case noModel

    // 오류 응답을 읽는다. 지출 한도는 다른 429와 같은 상태로 오고, 본문의 `error.details.error_code`로만 구별된다.
    static func from(status: Int, body: Data) -> ClaudeError {
        let code = (try? JSONDecoder().decode(JSONValue.self, from: body))?["error"]?["details"]?["error_code"]
        if code == .string("enforced_spend_limit_reached") { return .spendLimit }  // strings: data, API error code
        return .http(status: status, body: String(bytes: body, encoding: .utf8) ?? "")
    }
}
