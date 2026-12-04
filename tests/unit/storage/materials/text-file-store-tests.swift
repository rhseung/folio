import FolioDomain
import Foundation
import Testing

@testable import FolioStorage

struct TextFileStoreTests {
    private func tracked(hash: String?, size: Int64?) -> Material {
        Material(device: UUID(), at: .now, path: "Study/a.pdf", hash: hash, size: size, status: .classified)
    }

    @Test func aDownloadedPDFIsOursOnlyWhenItsContentIsWhatTheBuildWrote() {
        #expect(CourseStore.isBuilt(made: "a", hash: "a", size: 3, tracked: nil))
        #expect(!CourseStore.isBuilt(made: "a", hash: "b", size: 3, tracked: tracked(hash: "a", size: 3)))
        #expect(!CourseStore.isBuilt(made: nil, hash: "a", size: 3, tracked: tracked(hash: "a", size: 3)))
    }

    // iCloud가 내려 둔 파일은 해시가 nil이다. 추적이 기록한 해시와 크기가 그대로면 빌드가 쓴 그 파일이다.
    @Test func anEvictedPDFIsOursWhenTrackingStillRecordsTheBuiltFile() {
        #expect(CourseStore.isBuilt(made: "a", hash: nil, size: 3, tracked: tracked(hash: "a", size: 3)))
        #expect(!CourseStore.isBuilt(made: "a", hash: nil, size: 4, tracked: tracked(hash: "a", size: 3)))
        #expect(!CourseStore.isBuilt(made: "a", hash: nil, size: 3, tracked: tracked(hash: "b", size: 3)))
        #expect(!CourseStore.isBuilt(made: "a", hash: nil, size: 3, tracked: tracked(hash: nil, size: 3)))
        #expect(!CourseStore.isBuilt(made: "a", hash: nil, size: 3, tracked: nil))
        #expect(!CourseStore.isBuilt(made: "a", hash: nil, size: nil, tracked: tracked(hash: "a", size: nil)))
    }
}
