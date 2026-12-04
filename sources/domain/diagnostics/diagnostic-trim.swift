import FolioCore
import Foundation

// MetricKit의 호출 스택 트리는 멈춘 동안 뜬 모든 갈래를 담는다. 2초짜리 멈춤 하나가 81MB(중첩 깊이 267)였고, 이것을 앱이 다시
// 읽느라 또 멈추고 그 멈춤이 더 큰 보고를 만들었다. 그래서 뿌리 프레임마다 표본이 가장 많은 갈래 하나만 남긴다.
public enum DiagnosticTrim {
    // 깊은 재귀에서는 부른 쪽(뿌리 쪽)과 실제로 돌던 곳(끝 쪽)이 모두 필요하므로 양 끝을 남기고 가운데를 덜어 낸다.
    static let keptFromRoot = 64
    static let keptFromLeaf = 64

    static let rootsKey = "callStackRootFrames"  // strings: data, MetricKit JSON keys
    static let subFramesKey = "subFrames"  // strings: data, MetricKit JSON keys
    static let sampleCountKey = "sampleCount"  // strings: data, MetricKit JSON keys
    static let elidedKey = "elidedFrames"  // strings: data, written into exported reports

    public static func trim(_ value: JSONValue) -> JSONValue {
        switch value {
        case .object(var fields):
            for (key, field) in fields {
                if key == rootsKey, case .array(let roots) = field {
                    fields[key] = .array(roots.map(heaviestPath))
                } else {
                    fields[key] = trim(field)
                }
            }
            return .object(fields)
        case .array(let items): return .array(items.map(trim))
        case .null, .bool, .number, .string: return value
        }
    }

    // 프레임마다 자식을 하나만 남긴 사슬을 돌려준다. 트리가 깊으므로 재귀하지 않는다.
    static func heaviestPath(_ root: JSONValue) -> JSONValue {
        var path: [JSONValue] = []
        var next: JSONValue? = root
        while let frame = next {
            next = nil
            if case .array(let children) = frame[subFramesKey] {
                next = children.max { samples($0) < samples($1) }
            }
            var bare = frame
            bare[subFramesKey] = nil
            path.append(bare)
        }
        // 덜어 낸 자리의 표시도 한 칸이므로, 줄인 사슬을 다시 줄여도 그대로이게 한 칸을 더 둔다.
        if path.count > keptFromRoot + keptFromLeaf + 1 {
            let elided = path.count - keptFromRoot - keptFromLeaf
            path = Array(path.prefix(keptFromRoot)) + [[elidedKey: .number(Double(elided))]] + Array(path.suffix(keptFromLeaf))
        }
        var chain: JSONValue?
        for var frame in path.reversed() {
            frame[subFramesKey] = .array(chain.map { [$0] } ?? [])
            chain = frame
        }
        return chain ?? root
    }

    private static func samples(_ frame: JSONValue) -> Double {
        if case .number(let n)? = frame[sampleCountKey] { return n }
        return 0
    }
}
