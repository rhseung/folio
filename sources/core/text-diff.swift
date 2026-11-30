import Foundation

public enum TextDiff {
    public enum Line: Hashable, Sendable {
        case same(String)
        case removed(String)
        case added(String)
        case skipped(Int)
    }

    public static func lines(from old: String, to new: String, context: Int = 2) -> [Line] {
        fold(full(from: split(old), to: split(new)), context: context)
    }

    public static func full(from old: [String], to new: [String]) -> [Line] {
        let difference = new.difference(from: old)
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }

        var out: [Line] = []
        var i = 0, j = 0
        while i < old.count || j < new.count {
            if i < old.count, removed.contains(i) {
                out.append(.removed(old[i]))
                i += 1
            } else if j < new.count, inserted.contains(j) {
                out.append(.added(new[j]))
                j += 1
            } else {
                out.append(.same(old[i]))
                i += 1
                j += 1
            }
        }
        return out
    }

    // "1 line skipped" 표시도 한 줄을 차지하므로, 두 줄 이상을 숨길 때만 접는다.
    public static func fold(_ lines: [Line], context: Int) -> [Line] {
        guard lines.contains(where: { if case .same = $0 { false } else { true } }) else { return [] }
        var out: [Line] = []
        var run: [Line] = []
        func flush(leading: Bool, trailing: Bool) {
            let keepHead = leading ? 0 : context, keepTail = trailing ? 0 : context
            if run.count - keepHead - keepTail >= 2 {
                out += run.prefix(keepHead)
                out.append(.skipped(run.count - keepHead - keepTail))
                out += run.suffix(keepTail)
            } else {
                out += run
            }
            run = []
        }

        for line in lines {
            if case .same = line {
                run.append(line)
            } else {
                flush(leading: out.isEmpty, trailing: false)
                out.append(line)
            }
        }
        flush(leading: false, trailing: true)
        return out
    }

    public struct Row: Hashable, Sendable {
        public var line: Line
        // 고친 줄에서 달라진 글자의 구간이다(글자 수로 센 자리).
        public var changed: Range<Int>?

        public init(line: Line, changed: Range<Int>? = nil) {
            self.line = line
            self.changed = changed
        }
    }

    // 지운 줄들에 더한 줄들이 같은 수만큼 바로 이어지면 차례대로 짝지어 한 줄을 고친 것으로 본다. 수가 다르면 어느 줄이 어느
    // 줄이 됐는지 알 수 없어 짝짓지 않는다.
    public static func rows(_ lines: [Line]) -> [Row] {
        var out = lines.map { Row(line: $0) }
        var i = 0
        while i < lines.count {
            guard case .removed = lines[i] else {
                i += 1
                continue
            }
            var removed: [String] = [], added: [String] = []
            var j = i
            while j < lines.count, case .removed(let s) = lines[j] {
                removed.append(s)
                j += 1
            }
            while j < lines.count, case .added(let s) = lines[j] {
                added.append(s)
                j += 1
            }
            if removed.count == added.count {
                for k in removed.indices {
                    guard let span = changed(from: removed[k], to: added[k]) else { continue }
                    out[i + k].changed = span.old
                    out[i + removed.count + k].changed = span.new
                }
            }
            i = j
        }
        return out
    }

    // 앞뒤로 같은 글자를 뺀 가운데가 달라진 구간이다. 같은 글자가 짧은 쪽의 절반에 못 미치면 고친 줄이 아니라 다른 줄로 본다.
    // 그런 줄은 거의 전체가 구간이 되어 강조가 아무것도 가려내지 못한다. 긴 쪽으로 재면 문장을 덧붙인 줄이 빠진다. 옛 줄이
    // 통째로 남아 있어도 새 줄의 절반이 안 될 수 있다.
    public static func changed(from old: String, to new: String) -> (old: Range<Int>, new: Range<Int>)? {
        let a = Array(old), b = Array(new)
        let shorter = min(a.count, b.count)
        var prefix = 0
        while prefix < shorter, a[prefix] == b[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < shorter - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
        guard prefix + suffix > 0, (prefix + suffix) * 2 >= shorter else { return nil }
        let span = (old: prefix..<(a.count - suffix), new: prefix..<(b.count - suffix))
        return span.old.isEmpty && span.new.isEmpty ? nil : span
    }

    // 마지막 줄 끝의 줄바꿈은 새 줄을 시작하지 않는다.
    public static func split(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if text.hasSuffix("\n") { lines.removeLast() }
        return lines
    }
}
