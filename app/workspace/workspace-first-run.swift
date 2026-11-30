import FolioDomain
import FolioStorage
import Foundation

extension Workspace {
    // 컨테이너에 GIST 폴더가 있으면 기억한 폴더보다 먼저 연다. 기기마다 다른 폴더를 열면 같은 과목이 두 곳에서 따로 고쳐진다.
    // 기억한 폴더는 그때 잊는다. 옮기고 남긴 옛 폴더를 북마크가 따라가므로, 컨테이너가 잠깐 보이지 않는 날 그 사본을 열게 된다.
    // 컨테이너를 묻는 호출은 처음에 오래 걸릴 수 있어 Apple이 메인 스레드 밖에서 부르라고 하지만, 답을 알아야 첫 화면을 고를 수
    // 있고 그 전에 폴더가 없는 상태를 거치면 첫 실행 화면이 잠깐 보인다.
    func openAtLaunch() {
        let container = CloudContainer.documents()
        if let container, CloudContainer.holdsGIST(container) {
            UserDefaults.standard.removeObject(forKey: Self.bookmarkKey)
            openWhenHere(container, remember: false)
        } else if UserDefaults.standard.data(forKey: Self.bookmarkKey) != nil {
            openRemembered()
        } else if let container {
            awaitContainer(container)
        } else {
            showsFirstRun = true
        }
    }

    private func awaitContainer(_ container: URL) {
        folderTrouble = .arriving
        folderWait?.cancel()
        folderWait = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled else { return }
                if CloudContainer.holdsGIST(container) {
                    openWhenHere(container, remember: false)
                    return
                }
            }
        }
    }

    func openRemembered() {
        let shown = UserDefaults.standard.string(forKey: Self.pathKey) ?? ""
        var stale = false
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey),
            let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale)
        else {
            folderTrouble = .missing(path: shown)
            return
        }
        _ = url.startAccessingSecurityScopedResource()
        openWhenHere(url, remember: stale)
    }

    // 아직 iCloud에 있는 폴더를 열면 실제 파일 대신 빈 파일을 읽고, 다음 저장이 실제 파일을 덮어쓴다.
    @discardableResult
    func openWhenHere(_ url: URL, remember: Bool = true) -> Bool {
        let path = url.path(percentEncoded: false)
        switch FolderProbe.availability(of: url, download: true) {
        case .ready:
            open(url, remember: remember)
            return true
        case .missing:
            folderTrouble = .missing(path: path)
        case .downloading(let done, let total):
            folderTrouble = .downloading(path: path, done: done, total: total)
            waitForDownload(url, remember: remember)
        }
        return false
    }

    func stopWaiting() {
        folderWait?.cancel()
        folderTrouble = nil
    }

    private func waitForDownload(_ url: URL, remember: Bool) {
        folderWait?.cancel()
        folderWait = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                let path = url.path(percentEncoded: false)
                switch FolderProbe.availability(of: url) {
                case .ready: open(url, remember: remember); return
                case .missing: folderTrouble = .missing(path: path); return
                case .downloading(let done, let total): folderTrouble = .downloading(path: path, done: done, total: total)
                }
            }
        }
    }

    var isInFirstRun: Bool { gist == nil || showsFirstRun }

    func finishFirstRun() {
        showsFirstRun = false
    }
}
