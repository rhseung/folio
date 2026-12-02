import FolioDomain
import SwiftUI

struct PeopleView: View {
    @State private var model: PeopleModel
    @Environment(\.place) private var place
    @Environment(\.phoneShell) private var phone
    @Environment(\.openLink) private var openLink
    @Environment(\.goBack) private var goBack
    @Environment(\.openURL) private var openURL

    init(workspace: Workspace) {
        _model = State(initialValue: PeopleModel(workspace: workspace))
    }

    func openCourse(_ id: UUID) { openLink(.course(id)) }

    var body: some View {
        CatalogEditing { $catalog in
            let shown = model.shown(in: catalog)
            Group {
                if phone {
                    let picked = place?.link.selection(of: .person).flatMap { $0 }
                    if picked == nil { cards($catalog) } else { page($catalog, shown: model.picked(picked, in: catalog)) }
                } else {
                    ColumnSplit(kind: .people, fold: .list(showingPage: model.selection != nil)) {
                        list($catalog, shown: shown)
                    } content: {
                        page($catalog, shown: shown)
                    }
                }
            }
            .confirmationDialog(
                String(localized: .peopleRemoveConfirm(model.removing?.name ?? "")),
                isPresented: Binding(get: { model.removing != nil }, set: { if !$0 { model.removing = nil } }),
                presenting: model.removing
            ) { person in
                Button(.commonDelete, role: .destructive) {
                    model.remove(person, from: &catalog)
                    if phone { goBack() }
                }
            } message: { person in
                Text(model.removalMessage(person))
            }
        }
        .navigationTitle(.peopleTitle)
        .onChange(of: model.openable) { _, id in
            guard let id else { return }
            model.opening = nil
            openLink(AppLink(.person, id))
        }
        .onChange(of: place, initial: true) { _, entry in
            guard let entry else { return }
            if let pick = entry.link.selection(of: .person) { model.selection = pick }
        }
    }

    @ViewBuilder func page(_ catalog: Binding<Catalog>, shown: UUID?) -> some View {
        let people = catalog.wrappedValue.people
        if let i = people.firstIndex(where: { $0.id == shown }) {
            detail(people[i], person: catalog.people.element(id: people[i].id, fallback: people[i]))
        } else {
            ContentUnavailableView(String(localized: .peopleChoose), systemImage: "person.2")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.Palette.page)
        }
    }

    func cards(_ catalog: Binding<Catalog>) -> some View {
        let groups = model.groups(in: catalog.wrappedValue)
        let taughtCount = model.taughtCount
        return Page {
            PageHead {
                PageHeader(title: String(localized: .peopleTitle))
            } actions: {
                Button(.peopleAdd) { model.opening = model.add(to: &catalog.wrappedValue) }.buttonStyle(.capsule)
            }
            SearchField(prompt: String(localized: .peopleSearch), text: $model.query)
            ForEach(groups, id: \.role) { role, people in
                Block(role.label, note: "\(people.count)") {
                    Card {
                        ForEach(people) { p in
                            CardRow(last: p.id == people.last?.id) {
                                Avatar(name: p.name, id: p.id)
                                Text(model.name(p)).font(Theme.Typeface.bodyStrong).lineLimit(1)
                                Spacer(minLength: Theme.Space.s)
                                if let n = taughtCount[p.id] {
                                    Text(.peopleCourseCount(n)).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                                }
                                RowChevron()
                            }
                            .opens { openLink(AppLink(.person, p.id)) }
                            .contextMenu { ItemMenu(source: menu(p)) }
                        }
                    }
                }
            }
            if groups.isEmpty { EmptyLine(model.emptyList) }
        }
    }

    func menu(_ p: Person) -> PersonMenuSource {
        PersonMenuSource(
            person: p, host: .list, mail: model.mail(p), remove: { model.removing = p }, openLink: openLink,
            openURL: openURL)
    }

    func list(_ catalog: Binding<Catalog>, shown: UUID?) -> some View {
        let groups = model.groups(in: catalog.wrappedValue)
        let taughtCount = model.taughtCount
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack {
                SearchField(prompt: String(localized: .peopleSearch), text: $model.query)
                ColumnPick {
                    model.add(to: &catalog.wrappedValue)
                } label: {
                    Label(.commonAdd, systemImage: "plus")
                }
                .buttonStyle(.ghostIcon)
                .help(Text(.peopleAdd))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    ForEach(groups, id: \.role) { role, people in
                        Caption(String(localized: .peopleGroup(role.label, people.count)))
                            .padding(.horizontal, Theme.Space.s).padding(.top, role == groups.first?.role ? 0 : Theme.Space.m).padding(
                                .bottom, Theme.Space.xs)
                        ForEach(people) { p in
                            let chosen = shown == p.id
                            ColumnPick {
                                openLink(AppLink(.person, p.id))
                            } label: {
                                HStack(spacing: Theme.Space.s + 2) {
                                    Avatar(name: p.name, id: p.id)
                                    Text(model.name(p)).fontWeight(chosen ? .semibold : .regular).lineLimit(1)
                                    Spacer()
                                    if let n = taughtCount[p.id] {
                                        Text(.peopleCourseCount(n)).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                                    }
                                }
                                .padding(Theme.Inset.listRow)
                                .background(chosen ? Theme.Palette.fill : .clear, in: .rect(cornerRadius: Theme.Radius.control))
                                .contentShape(.rect)
                            }
                            .buttonStyle(.pointing(.plain))
                            .contextMenu {
                                ItemMenu(source: menu(p))
                            }
                        }
                    }
                    if groups.isEmpty { EmptyLine(model.emptyList).padding(.top, Theme.Space.s) }
                }
            }
            .overflowFade(.vertical)
        }
        .padding(.horizontal, Theme.Inset.panel)
        .padding(.vertical, Theme.Space.l)
        .clearOfColumnButtons(inset: Theme.Space.l)
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.text)
        .columnBackground()
    }

    func detail(_ p: Person, person: Binding<Person>) -> some View {
        let taught = model.taught(by: p.id)
        return Page {
            HStack(alignment: .center, spacing: Theme.Space.l) {
                Avatar(name: p.name, id: p.id, size: 56)
                PageHeader(title: model.name(p), subtitle: model.subtitle(p))
                Spacer(minLength: 0)
                if !phone, let url = model.mail(p) {
                    Link(destination: url) { Label(.peopleMail, systemImage: "envelope") }
                        .buttonStyle(.pointing(.bordered)).help(p.email)
                }
                if !phone {
                    Button(.commonDelete, systemImage: "trash", role: .destructive) { model.removing = p }
                        .buttonStyle(.ghostIcon).help(Text(.peopleRemoveHelp))
                }
            }
            if phone, let url = model.mail(p) {
                Button(.peopleMail) { openURL(url) }.buttonStyle(.capsule)
            }
            Block(String(localized: .peopleContact)) {
                Card {
                    FormRow(label: String(localized: .peopleFieldName)) {
                        InlineField(String(localized: .peopleFieldName), text: person.name)
                    }
                    FormRow(label: String(localized: .peopleFieldRole)) {
                        Select(selection: person.role, options: PersonRole.allCases.map { ($0, $0.label) })
                    }
                    FormRow(label: String(localized: .peopleFieldEmail)) { InlineField(model.emailPrompt, text: person.email) }
                    FormRow(label: String(localized: .peopleFieldOffice)) {
                        InlineField(String(localized: .peopleFieldOfficeExample), text: person.office)
                    }
                    FormRow(label: String(localized: .peopleFieldOfficeHours), last: true) {
                        InlineField(String(localized: .peopleFieldOfficeHoursExample), text: person.officeHours)
                    }
                }
            }
            Block(String(localized: .peopleTaught)) {
                Card {
                    if taught.isEmpty {
                        CardRow(last: true) { EmptyLine(String(localized: .peopleTaughtEmpty)) }
                    }
                    ForEach(Array(taught.enumerated()), id: \.element.course.id) { i, item in
                        let opens = model.opens(item.course.id)
                        CardRow(last: i == taught.count - 1) {
                            CourseMark(model.workspace, item.course.id)
                            Text(item.course.title).lineLimit(1)
                            Spacer(minLength: Theme.Space.m)
                            Text(item.semester?.title ?? "").font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                            Image(systemName: "chevron.right").font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                                .opacity(opens ? 1 : 0)
                        }
                        .opens(opens ? { openCourse(item.course.id) } : nil)
                        .contextMenu { if opens { Button(.commonOpenCourse) { openCourse(item.course.id) } } }
                    }
                }
            }
            TextArea(label: String(localized: .peopleMemo), detail: String(localized: .peopleMemoDetail), text: person.memo)
            if phone {
                Button(role: .destructive) {
                    model.removing = p
                } label: {
                    Card {
                        CardRow(last: true) {
                            Text(.commonDelete).foregroundStyle(Theme.Palette.danger).frame(maxWidth: .infinity)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.pointing(.plain))
            }
        }
    }
}
