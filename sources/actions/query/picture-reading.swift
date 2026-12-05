import Foundation

// 그림을 함께 돌려주는 읽기의 결과다. 읽기는 그림을 `ReadContext.attach`로 붙이고 결과에는 그림마다 이름표를 적는다. 그림을
// 놓은 쪽이 그 자리를 놓은 곳(파일 경로나 이미지 블록의 이름표)으로 바꾼다.
public protocol PictureReading: Encodable {
    mutating func place(_ placed: [String: String])
}
