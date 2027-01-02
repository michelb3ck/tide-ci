import SwiftUI
import TideCore




enum TaskRoute: Hashable {

    case task(UUID)

    case form(UUID?)
}




















struct TasksScreen: View {
    let defaults: ShellDefaults








    init(defaults: ShellDefaults) {
        self.defaults = defaults
        _mode = State(initialValue: TaskMode.stored(in: defaults))
    }

    @Environment(Library.self) private var library
    @State private var path: [TaskRoute] = []
    @State private var filterIsOpen = false




    @State private var mode: TaskMode





    @State private var weekDate = Date()











    @State private var areaFilter: AreaFilter?

    #if os(iOS)




    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var hasRoomForColumns: Bool { horizontalSizeClass == .regular }
    #else

    private var hasRoomForColumns: Bool { true }
    #endif

    var body: some View {
        NavigationStack(path: $path) {







            VStack(spacing: 0) {
                modePicker
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                Group {



                    if mode == .week {
                        weekLayout
                    } else if board.cardCount == 0 {
                        emptyList
                    } else if hasRoomForColumns {
                        columnLayout
                    } else {
                        sectionLayout
                    }
                }
            }
            .onAppear { areaFilter = AreaFilter(defaults: defaults) }
            .navigationTitle(ShellTab.tasks.title)
            .toolbar { toolbar }




            .sheet(isPresented: $filterIsOpen, onDismiss: {
                areaFilter = AreaFilter(defaults: defaults)
            }) {
                AreaFilterSheet(prefix: "tasks.filter", areas: library.areas, defaults: defaults) {
                    filterIsOpen = false
                    areaFilter = AreaFilter(defaults: defaults)
                }
            }
            .navigationDestination(for: TaskRoute.self) { route in
                switch route {
                case .task(let id): TaskDetails(taskId: id, path: $path)
                case .form(let id): TaskForm(taskId: id, path: $path)
                }
            }
        }
    }











    private var modePicker: some View {
        Picker("Ansicht", selection: modeBinding) {
            ForEach(TaskMode.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("tasks.mode")
    }






    private var modeBinding: Binding<TaskMode> {
        Binding(get: { mode },
                set: { chosen in
                    mode = chosen
                    chosen.store(in: defaults)
                })
    }



    private var weekLayout: some View {
        TaskWeekView(week: TaskViews.week(snapshot, containing: weekDate, filter: filter),
                     timeZoneId: snapshot.timeZoneId,
                     hasRoomForColumns: hasRoomForColumns,
                     row: { card in row(for: card) },
                     onPrev: { stepWeek(-1) },
                     onNext: { stepWeek(1) })
    }






    private func stepWeek(_ steps: Int) {
        weekDate = CalendarNavigation.step(steps, of: .week, from: weekDate,
                                           timeZoneId: snapshot.timeZoneId)
    }











    private var emptyList: some View {
        List {
            Text(ShellTab.tasks.emptyText ?? "")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("tasks.empty")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.list")
    }


    private var sectionLayout: some View {
        List {
            ForEach(board.columns, id: \.areaId) { column in
                Section {
                    ForEach(column.cards, id: \.taskId) { card in
                        row(for: card)
                    }
                } header: {
                    header(for: column)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.list")
    }




    private var columnLayout: some View {
        ScrollView([.horizontal, .vertical]) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(board.columns, id: \.areaId) { column in
                    VStack(alignment: .leading, spacing: 8) {
                        header(for: column)
                        ForEach(column.cards, id: \.taskId) { card in
                            row(for: card)
                            Divider()
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(width: 280, alignment: .leading)






                    .accessibilityElement(children: .contain)
                }
            }
            .padding()



            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tasks.columns")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.list")
    }










    private func header(for column: TaskColumn) -> some View {
        Text("\(column.name) (\(column.cards.count))")
            .accessibilityIdentifier(sectionIdentifier(of: column))
            .accessibilityLabel(spokenHeader(for: column))
    }

    private func sectionIdentifier(of column: TaskColumn) -> String {
        guard let areaId = column.areaId else { return "tasks.area.none" }
        return "tasks.area.\(areaId.uuidString.lowercased())"
    }

    private func spokenHeader(for column: TaskColumn) -> String {
        let count = column.cards.count
        return "\(column.name), \(count) \(count == 1 ? "Aufgabe" : "Aufgaben")"
    }


    private func row(for card: TaskCard) -> some View {
        NavigationLink(value: TaskRoute.task(card.taskId)) {
            VStack(alignment: .leading) {
                Text(card.title)
                Text(subtitle(for: card))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("tasks.card.\(card.taskId.uuidString.lowercased())")
        .accessibilityLabel(spokenRow(for: card))
    }








    private func subtitle(for card: TaskCard) -> String {
        guard let task = task(of: card) else { return "" }
        return [TaskWords.kindWord(for: task.kindId, in: library.kinds),
                TaskWords.duration(task),
                TaskDraft.groupWord(for: task)]
            .compactMap { $0 }.joined(separator: " · ")
    }







    private func spokenRow(for card: TaskCard) -> String {
        guard let task = task(of: card) else { return card.title }
        return ([card.title, TaskWords.kindWord(for: task.kindId, in: library.kinds)]
                + [TaskWords.spokenDuration(task)]
                + [TaskDraft.spokenGroupWord(for: task)].compactMap { $0 })
            .joined(separator: ", ")
    }



    private var snapshot: Snapshot { library.snapshot() }

    private var filter: AreaFilter { areaFilter ?? AreaFilter(defaults: defaults) }

    private var board: TaskBoard { TaskViews.board(snapshot, filter: filter) }

    private func task(of card: TaskCard) -> TideTask? {
        library.tasks.first { $0.meta.id == card.taskId }
    }



    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("Neue Aufgabe") { path.append(.form(nil)) }
                .accessibilityIdentifier("tasks.add")
        }
        ToolbarItem(placement: .primaryAction) {





            Button { filterIsOpen = true } label: {
                Label(filterSpoken, systemImage: filterIcon)
            }
            .labelStyle(.iconOnly)
            .accessibilityIdentifier("tasks.filter")
        }
    }




    private var filterIcon: String {
        shownAreaCount < library.areas.count
            ? "line.3.horizontal.decrease.circle.fill"
            : "line.3.horizontal.decrease.circle"
    }

    private var filterSpoken: String {
        "Bereiche, \(shownAreaCount) von \(library.areas.count) sichtbar"
    }

    private var shownAreaCount: Int {
        library.areas.filter { filter.isVisible($0) }.count
    }
}
