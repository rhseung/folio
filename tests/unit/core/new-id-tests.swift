import FolioCore
import Foundation
import PropertyBased
import Testing

struct NewIDTests {
    @Test func aSeedRepeatsItsIDsAndKeysCountApart() async {
        await propertyCheck(input: Gen.int(in: 0...3).array(of: 1...30)) { picks in
            let seed = UUID()
            let keys = picks.map { "k\($0)" }
            let run = { NewID.seeded(by: seed) { keys.map(NewID.make) } }
            let ids = run()
            #expect(ids == run())
            #expect(Set(ids).count == ids.count)
            // 다른 열쇠가 끼어들어도 한 열쇠의 ID는 그 열쇠만 만든 실행과 같다.
            for key in Set(keys) {
                let alone = NewID.seeded(by: seed) { keys.filter { $0 == key }.map(NewID.make) }
                #expect(zip(keys, ids).filter { $0.0 == key }.map(\.1) == alone)
            }
        }
    }

    @Test func withoutASeedOrWithAnotherSeedIDsDiffer() {
        #expect(NewID.make("unit") != NewID.make("unit"))
        #expect(NewID.seeded(by: UUID()) { NewID.make("unit") } != NewID.seeded(by: UUID()) { NewID.make("unit") })
    }
}
