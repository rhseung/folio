import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation

extension Workspace {
    var runsOnFixture: Bool { ProcessInfo.processInfo.environment[Self.environmentKey] != nil }

    // MARK: Study time

    func logStudySession(course id: UUID, _ span: DateInterval, screen: String) {
        // 하루 단위 그래프에서 1분 미만은 의미 없는 값이다.
        guard span.duration >= 60, let course = course(id) else { return }
        perform {
            // folio:not-an-action study time is an activity log, not a data change
            try course.store.log.append(
                StudySessionEvent(courseId: id, start: span.start, end: span.end, screen: screen), device: device, at: span.end)
        }
    }

    // MARK: Catalog

    func saveCatalog(_ new: Catalog) {
        guard catalogLoaded else {
            error = String(localized: .workspaceCatalogUnreadable)
            return
        }
        run(CatalogSet(catalog: new))
    }

    func saveSettings(_ new: Settings) {
        run(SettingsSet(settings: new))
    }

    // MARK: Backup

    #if os(macOS)
    private var backupFolder: String { (settings.backup.folder as NSString).expandingTildeInPath }

    var backupStore: BackupStore? {
        gist.map {
            _ = BackupFolderAccess.open(backupFolder)
            return BackupStore(gist: $0, folder: URL(filePath: backupFolder, directoryHint: .isDirectory))
        }
    }

    var backupFolderNeedsPick: Bool { !BackupFolderAccess.open(backupFolder) }

    func rememberBackupFolder(_ url: URL) { BackupFolderAccess.remember(url) }

    @discardableResult
    func backUpNow() async -> Bool {
        guard let gist else { return false }
        _ = BackupFolderAccess.open(backupFolder)
        let device = device, calendar = calendar
        do {
            try await Task.detached { try BackupCreate().run(ActionContext(gist: gist, device: device, calendar: calendar)) }.value
            return true
        } catch {
            self.error = String(localized: .workspaceBackupFailed(explain(error)))
            return false
        }
    }

    func backUpIfDue() async {
        guard settings.backup.enabled, !runsOnFixture, let store = backupStore,
            store.archives().first?.day != LocalDate(.now, in: calendar)
        else { return }
        await backUpNow()
    }

    func restore(_ courseId: UUID, from archive: BackupStore.Archive) async -> URL? {
        guard let gist else { return nil }
        _ = BackupFolderAccess.open(backupFolder)
        let device = device, calendar = calendar, day = archive.day
        do {
            let notes = try await Task.detached {
                let ctx = ActionContext(gist: gist, device: device, calendar: calendar)
                try BackupRestore(course: courseId, day: day).run(ctx)
                return ctx.notes
            }.value
            return notes.last.map { URL(filePath: $0, directoryHint: .isDirectory) }
        } catch {
            self.error = String(localized: .workspaceRestoreFailed(explain(error)))
            return nil
        }
    }
    #endif
}
