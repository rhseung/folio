import FolioCore
import Foundation
import PropertyBased
import Testing

struct JSONValueTests {
    @Test func parsingTellsBooleansFromNumbers() throws {
        let value = try JSONValue(json: Data(#"{"a": true, "b": 1, "c": 0, "d": 2.5, "e": null, "f": ["x", false], "g": 1e20}"#.utf8))
        #expect(value == ["a": true, "b": 1, "c": 0, "d": .number(2.5), "e": .null, "f": ["x", false], "g": .number(1e20)])
    }

    @Test func parsingAgreesWithTheDecoder() async {
        let leaf = Gen.oneOf(
            Gen.bool.map(JSONValue.bool), Gen.int(in: -1_000_000...1_000_000).map { JSONValue.number(Double($0)) },
            Gen.character(in: "가"..."힣").string(of: 0...6).map(JSONValue.string))
        let object = PropertyBased.zip(Gen.character(in: "a"..."z").string(of: 1...4), leaf).array(of: 0...6)
            .map { JSONValue.object(Dictionary($0, uniquingKeysWith: { a, _ in a })) }
        let value = Gen.oneOf(leaf, object, object.array(of: 0...4).map(JSONValue.array))
        await propertyCheck(input: value) { value in
            let data = try JSONEncoder().encode(value)
            #expect(try JSONValue(json: data) == JSONDecoder().decode(JSONValue.self, from: data))
        }
    }
}
