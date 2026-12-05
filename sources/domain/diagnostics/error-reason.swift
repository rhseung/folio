import Foundation

// 화면에 보이는 오류 문구는 모두 이 값을 거친다. `"\(error)"`는 NSError의 userInfo와 파일 URL을 그대로 펼치므로, 디스크가 가득
// 찬 것 같은 원인 하나가 파일마다 여러 줄로 되풀이되어 창이 화면보다 길어진다.
public enum ErrorReason: Sendable, Hashable {
    case diskFull
    case noPermission
    case missing
    case inCloud
    case damaged
    case newerVersion
    case notUTF8
    case exists
    case offline
    // 이미 사람이 읽을 문장이다(규칙에 막힌 액션의 이유).
    case message(String)
    // 분류하지 못한 오류다. 원인을 찾을 수 있도록 도메인과 코드만 덧붙이고, 파일 경로가 든 설명은 보이지 않는다.
    case unknown(code: String)

    public init(_ error: any Error) {
        if let explained = error as? any ExplainedError {
            self = explained.reason
        } else if error is DecodingError {
            self = .damaged
        } else if let known = Self.classify(error as NSError) {
            self = known
        } else if let text = (error as? any LocalizedError)?.errorDescription {
            self = .message(text)
        } else if type(of: error) is AnyClass {
            // 시스템이 만든 NSError다. 설명이 사용자의 언어로 되어 있다.
            self = .message((error as NSError).localizedDescription)
        } else {
            // Swift 타입의 오류는 설명이 "작업을 완료할 수 없습니다.(모듈.타입 오류 0.)"뿐이라 코드만 남긴다.
            self = .unknown(code: ErrorTrace(error).text)
        }
    }

    public var text: String {
        switch self {
        case .diskFull: String(localized: .errorReasonDiskFull)
        case .noPermission: String(localized: .errorReasonNoPermission)
        case .missing: String(localized: .errorReasonMissing)
        case .inCloud: String(localized: .errorReasonInCloud)
        case .damaged: String(localized: .errorReasonDamaged)
        case .newerVersion: String(localized: .errorReasonNewerVersion)
        case .notUTF8: String(localized: .errorReasonNotUtf8)
        case .exists: String(localized: .errorReasonExists)
        case .offline: String(localized: .errorReasonOffline)
        case .message(let text): text
        case .unknown(let code): String(localized: .errorReasonUnknown(code))
        }
    }

    // 진단 보고에 남기는 이름이다. 앱 버전이 달라도 같은 원인을 같은 이름으로 모을 수 있게 영어 낱말로 고정한다.
    public var key: String {
        switch self {
        case .diskFull: "diskFull"
        case .noPermission: "noPermission"
        case .missing: "missing"
        case .inCloud: "inCloud"
        case .damaged: "damaged"
        case .newerVersion: "newerVersion"
        case .notUTF8: "notUTF8"
        case .exists: "exists"
        case .offline: "offline"
        case .message: "message"
        case .unknown: "unknown"
        }
    }

    // 규칙에 막힌 액션처럼 사용자가 고칠 일은 진단 보고에 남기지 않는다. 그 문장에는 과목과 항목 이름도 들어 있다.
    public var isFault: Bool {
        if case .message = self { false } else { true }
    }

    // 바깥 오류가 일반 코드(NSFileReadUnknownError)이고 원인이 하위 오류(ENOSPC)에만 있는 경우가 있어 하위 오류까지 본다.
    static func classify(_ error: NSError) -> ErrorReason? {
        if let reason = codes[error.domain]?[error.code] { return reason }
        return ErrorTrace.underlying(error).lazy.compactMap(classify).first
    }

    static let codes: [String: [Int: ErrorReason]] = [
        NSPOSIXErrorDomain: [
            Int(ENOSPC): .diskFull, Int(EDQUOT): .diskFull, Int(EACCES): .noPermission, Int(EPERM): .noPermission,
            Int(EROFS): .noPermission, Int(ENOENT): .missing, Int(EEXIST): .exists,
        ],
        NSCocoaErrorDomain: [
            NSFileWriteOutOfSpaceError: .diskFull, NSFileReadNoPermissionError: .noPermission,
            NSFileWriteNoPermissionError: .noPermission, NSFileWriteVolumeReadOnlyError: .noPermission,
            NSFileNoSuchFileError: .missing, NSFileReadNoSuchFileError: .missing, NSFileWriteFileExistsError: .exists,
            NSFileReadCorruptFileError: .damaged, NSPropertyListReadCorruptError: .damaged, NSCoderReadCorruptError: .damaged,
            NSCoderValueNotFoundError: .damaged, NSFileReadInapplicableStringEncodingError: .notUTF8,
            NSUbiquitousFileUnavailableError: .inCloud,
        ],
        NSURLErrorDomain: [
            NSURLErrorNotConnectedToInternet: .offline, NSURLErrorNetworkConnectionLost: .offline, NSURLErrorTimedOut: .offline,
            NSURLErrorCannotFindHost: .offline, NSURLErrorCannotConnectToHost: .offline, NSURLErrorDNSLookupFailed: .offline,
            NSURLErrorDataNotAllowed: .offline,
        ],
    ]
}
