import Foundation

public enum Korean {
    static func hasFinalConsonant(_ word: String) -> Bool {
        guard let last = word.unicodeScalars.last(where: { !CharacterSet.whitespaces.contains($0) }),
            (0xAC00...0xD7A3).contains(last.value)
        else { return false }
        return (last.value - 0xAC00) % 28 != 0
    }

    public static func quoted(_ word: String, _ afterConsonant: String, _ afterVowel: String) -> String {
        "'\(word)'" + (hasFinalConsonant(word) ? afterConsonant : afterVowel)
    }

    // "'중간고사'을(를)"처럼 둘 다 적은 조사를 앞 글자에 맞춰 하나로 고친다. 한글로 끝나지 않는 이름("HW3")은 읽는 소리를 알 수 없어 그대로 둔다.
    public static func withParticles(_ text: String) -> String {
        text.replacing(/([가-힣])('?)(을\(를\)|이\(가\)|은\(는\)|과\(와\))/) { m in
            let both = m.output.3
            let one = hasFinalConsonant(String(m.output.1)) ? both.first : both.dropLast().last
            return m.output.1 + m.output.2 + (one.map(String.init) ?? "")
        }
    }

    public static func subject(_ word: String) -> String { word + (hasFinalConsonant(word) ? "이" : "가") }
    public static func object(_ word: String) -> String { word + (hasFinalConsonant(word) ? "을" : "를") }
}
