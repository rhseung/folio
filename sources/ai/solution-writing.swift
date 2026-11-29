import Foundation

// Claude가 쓰는 풀이의 언어 규칙이다. 문제는 시험이 영어로 나와서 영어로 쓰지만, 풀이는 사용자가 읽고 이해하는 글이라 한국어로
// 쓴다(2026-11-29 결정). 풀이의 원문이 영어여도(교수님 해설) 한국어로 옮기고, 용어는 옮기지 않는다. 풀이를 쓰는 작업(문제 뽑기,
// 문제지 쓰기, 빠진 풀이 쓰기)의 지시문에 붙인다. 노트의 증명은 Claude가 쓰지 않고 노트의 글 그대로 찍는다. 풀이는 문장마다 줄을
// 나눠 쓴다. 문장이 한 문단에 이어지면 풀이집에서 읽기 어렵다(2026-11-29, 사용자).
public enum SolutionWriting {
    public static let rule = """
        Write every "solution" in Korean (합니다체), whatever the language of the problem or of a solution document: the \
        student reads solutions to understand them and reads Korean faster. Keep it short, with formulas and symbols rather \
        than long prose. Lay it out for reading, one sentence per line: steps, events and cases as a numbered list with \
        one item each, any other sentence as a paragraph of its own, a blank line between parts, and the final answer on \
        a line of its own. Sentences never run on in one paragraph. Keep every technical term, theorem name, identifier and person's name in its original English \
        spelling (matching, vertex cover, augmenting path, sender, ACK, Hall) and never translate or transliterate a term: \
        "sender가 timeout 뒤 pkt1을 재전송합니다", not "송신자가 시간 초과 뒤 패킷 1을 재전송합니다". Keep all mathematics \
        unchanged. When a solution document is given, say what it says and no more: every step, value and final answer, in \
        its order. Statements, options and answers stay in English.
        """
}
