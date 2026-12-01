import Foundation

// 카드를 쓰는 모든 프롬프트가 함께 쓰는 규칙이다. 카드는 노트 옆에서도, 노트 없이 넘기기에서도 나오므로 그 한 장만 보고 답할 수
// 있어야 한다. 노트를 읽으며 쓴 카드는 노트가 붙인 이름("the AST SDT", "the six productions")에 기대어, 카드만 보면 무엇을 묻는지
// 알 수 없었다.
public enum CardWriting {
    public static let rule = """
        Every card must stand on its own: the student answers it seeing only that card, without the note or the slides \
        it came from. Ask one short thing per card, a definition or a concept. Say in full what the front is about; a \
        name the material coined, or a count of things the card does not show, tells the student nothing. Write "an \
        SDT that builds an AST while parsing", not "the AST SDT", and never "the six productions", "the grammar above", \
        "that table" or "this note". When a question is about a particular grammar, table or piece of code, put that \
        material on the front. If it is too long to fit on a card, do not write the card: that question belongs on a \
        problem sheet.
        """
}
