import FolioCore
import Foundation
import PropertyBased
import Testing

struct LoadStateTests {
    struct Broken: Error {}

    @Test func aFirstReadWaitsThenShowsItsValue() {
        var state = LoadState<[Int]>()
        #expect(state.phase == .waiting)
        let read = state.start()
        #expect(state.phase == .waiting)
        state.finish(.success([1, 2]), of: read)
        #expect(state.phase == .ready)
        #expect(state.value == [1, 2])
    }

    @Test func aReadAgainKeepsTheValueShownUntilItEnds() {
        var state = LoadState<Int>(3)
        let read = state.start()
        #expect(state.phase == .refreshing)
        #expect(state.value == 3)
        state.finish(.success(4), of: read)
        #expect(state.phase == .ready)
        #expect(state.value == 4)
    }

    @Test func aFailedFirstReadFailsButAFailedReadAgainKeepsTheValue() {
        var first = LoadState<Int>()
        first.finish(.failure(Broken()), of: first.start())
        #expect(first.phase == .failed)
        #expect(first.failure != nil)

        var again = LoadState<Int>(3)
        again.finish(.failure(Broken()), of: again.start())
        #expect(again.phase == .ready)
        #expect(again.value == 3)
        #expect(again.failure != nil)

        again.finish(.success(5), of: again.start())
        #expect(again.failure == nil)
    }

    // 읽기가 끝나는 순서와 상관없이, 마지막에 시작한 읽기의 값만 남고 그 읽기가 끝나기 전에는 읽는 중이다.
    @Test func onlyTheLastStartedReadLands() async {
        await propertyCheck(input: Gen.int(in: 1...8).array(of: 1...8)) { values in
            var state = LoadState<Int>()
            let reads = values.map { value in (state.start(), value) }
            for (read, value) in reads.reversed() {
                let landed = state.finish(.success(value), of: read)
                #expect(landed == (read == reads.last?.0))
            }
            #expect(state.value == values.last)
            #expect(state.phase == .ready)
        }
    }

    @Test func aReadRunsOffTheMainActor() async {
        let result = await LoadState<Bool>.read { !Thread.isMainThread }
        #expect((try? result.get()) == true)
    }
}
