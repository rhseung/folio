import FolioDomain
import SwiftUI

// iPhone의 오늘은 급한 것부터 둔다. 시간 막대는 이 폭에서 과목 이름이 잘려, 수업을 목록으로 보인다.
extension TodayView {
    @ViewBuilder func phoneBlocks(_ day: TodayModel.Day, now: Date) -> some View {
        VStack(spacing: Theme.Space.l) {
            OverdueAssignments(workspace: model.workspace)
            HistoryTodayNotice(workspace: model.workspace)
            LMSTodayNotice(workspace: model.workspace)
            AttendanceWarnings(model: model)
            UnfiledCoursesNotice(workspace: model.workspace)
            DiagnosticNotice(workspace: model.workspace)
        }
        phoneClasses(day)
        deadlinesBlock(day.summary)
        examsBlock(day.summary)
        phoneWrapUps(model.liveWrapUps)
        studyBlock(day.study, today: day.summary.studyDay)
        StudyTimeBlock(workspace: model.workspace)
    }

    @ViewBuilder func phoneClasses(_ day: TodayModel.Day) -> some View {
        if day.classes.isEmpty {
            EmptyCard(systemImage: "calendar", title: String(localized: .todayRibbonFree), detail: model.nextClassText)
        } else {
            let (shown, more) = model.shownClasses(day.classes, all: model.showsAllClasses)
            Block(String(localized: .todayClasses), note: "\(day.classes.count)") {
                Card {
                    ForEach(shown) { item in
                        classRow(item, last: item.id == shown.last?.id && more.isEmpty)
                    }
                    if !more.isEmpty { moreClasses(more) }
                }
            }
        }
    }

    func classRow(_ item: TodayModel.RibbonClass, last: Bool) -> some View {
        Button {
            if item.suggested != nil { model.openedClass = item } else { go(item.courseId, .sessions) }
        } label: {
            CardRow(last: last) {
                Text(model.clock(item.start)).font(Theme.Typeface.caption).monospacedDigit()
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .frame(width: Theme.Size.dayColumn, alignment: .leading)
                CourseDot(color: model.color(item.courseId))
                RowTitle(title: model.title(item.courseId), detail: model.room(item))
                Spacer(minLength: Theme.Space.s)
                if let state = model.state(item) {
                    Text(state.text).font(Theme.Typeface.caption)
                        .foregroundStyle(state.ongoing ? Theme.Palette.warning : Theme.Palette.textTertiary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .contextMenu {
            if let suggested = item.suggested {
                SuggestedSessionItems(item: suggested, primary: true, openNote: openNote(in: item.courseId))
            } else if let id = item.sessionId {
                SessionMenu(courseId: item.courseId, sessionId: id, openNote: openNote(in: item.courseId))
            }
        }
    }

    func moreClasses(_ more: [TodayModel.RibbonClass]) -> some View {
        Button {
            model.showsAllClasses = true
        } label: {
            CardRow(last: true) {
                Text(model.titles(more)).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                    .padding(.leading, Theme.Size.dayColumn + Theme.Size.dot + Theme.Space.m * 2)
                Spacer(minLength: Theme.Space.s)
                Text(.todayMoreClasses(more.count)).foregroundStyle(Theme.Palette.textTertiary)
            }
            .font(Theme.Typeface.caption)
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
    }

    @ViewBuilder func phoneWrapUps(_ items: [TodayModel.WrapUp]) -> some View {
        if !items.isEmpty {
            Block(String(localized: .todayWrapUp), note: "\(items.count)") {
                Card {
                    ForEach(items) { wrapUpRow($0, last: $0.id == items.last?.id) }
                }
            }
        }
    }

    func wrapUpRow(_ item: TodayModel.WrapUp, last: Bool) -> some View {
        Button {
            model.wrappingUp = item
        } label: {
            CardRow(last: last) {
                CourseMark(model.workspace, item.courseId)
                RowTitle(title: model.title(item.courseId), detail: model.wrapUpLine(item))
                Spacer(minLength: Theme.Space.s)
                RowChevron()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .contextMenu {
            SessionMenu(courseId: item.courseId, sessionId: item.session.id, openNote: openNote(in: item.courseId))
        }
    }

    func phoneNotes(_ notes: [TodaySummary.SessionItem]) -> some View {
        let (shown, more) = model.noteRows(notes, limit: model.showsAllNotes ? notes.count : TodayModel.noteLimit)
        return Block(title: String(localized: .todayReviewsNotes), note: "\(notes.count)") {
            if more > 0 { Button(String(localized: .todayMore(more))) { model.showsAllNotes = true }.buttonStyle(.ghost) }
        } content: {
            Card {
                ForEach(shown, id: \.session.id) { item in phoneNote(item, last: item.session.id == shown.last?.session.id) }
            }
        }
    }

    func phoneNote(_ item: TodaySummary.SessionItem, last: Bool) -> some View {
        let unfinished = item.session.reviewNoteUnfinished
        return Button {
            if let id = model.reviewNote(of: item) { openNote(in: item.courseId)(id) }
        } label: {
            CardRow(last: last) {
                LineIcon(symbol: "doc.text").foregroundStyle(model.color(item.courseId))
                RowTitle(title: model.sessionName(item.courseId, item.session), detail: model.title(item.courseId))
                Spacer(minLength: Theme.Space.s)
                if unfinished {
                    Text(.todayNoteUnfinished).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.warning)
                }
                RowChevron()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .contextMenu {
            SessionMenu(courseId: item.courseId, sessionId: item.session.id, openNote: openNote(in: item.courseId))
        }
    }
}
