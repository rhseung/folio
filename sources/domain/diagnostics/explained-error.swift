// Folio의 오류 타입은 자기 원인을 직접 알린다. Swift 타입의 오류는 NSError로 바꾸면 읽을 설명이 없어서, 알리지 않으면
// `ErrorReason`이 코드만 보이게 된다.
public protocol ExplainedError: Error {
    var reason: ErrorReason { get }
}
