import SwiftUI
import TideCore













struct ShellView: View {
    @State private var state: ShellState



    @State private var morePath: [MoreRoute] = []



    @State private var editingTaskId: UUID?



    @State private var sentenceProblem: String?
    private let defaults: ShellDefaults



    @Environment(Library.self) private var library

    init(defaults: ShellDefaults = DeviceDefaults()) {
        self.defaults = defaults
        _state = State(initialValue: ShellState(defaults: defaults))
    }

    var body: some View {
        TabView(selection: selection) {
            ForEach(ShellTab.allCases, id: \.self) { tab in










                VStack(spacing: 0) {
                    banner
                    screen(for: tab)
                }
                    .tabItem { tabItem(for: tab) }
                    .tag(tab)
            }
        }
        .preferredColorScheme(colorScheme)
        .sheet(isPresented: addSheetIsOpen, onDismiss: closeEditTarget) {


            AddSheet(taskId: editingTaskId,
                     onCancel: closeAddSheet,
                     onSaved: { id in
                         sentenceProblem = nil


                         if let saved = library.tasks.first(where: { $0.meta.id == id }) {
                             state.sentenceSaved(saved)
                         }
                         closeAddSheet()
                     })
                .preferredColorScheme(colorScheme)
        }






        .onChange(of: library.tasks) { state.savedSentenceChecked(in: library.tasks) }
    }



    private var selection: Binding<ShellTab> {
        Binding(get: { state.selected }, set: { tab in
            if tab == .more && state.selected == .more {
                morePath.removeAll()                     
            }
            if tab.isAction {
                editingTaskId = nil                      
            }
            state.select(tab)
        })
    }


    private var addSheetIsOpen: Binding<Bool> {
        Binding(get: { state.isAddSheetOpen }, set: { if !$0 { closeAddSheet() } })
    }








    private func closeAddSheet() {
        state.closeAddSheet()
    }







    private func closeEditTarget() {
        guard !state.isAddSheetOpen else { return }
        editingTaskId = nil
    }








    @ViewBuilder
    private var banner: some View {
        if let task = savedSentenceTask {
            SentenceBanner(line: SentenceWords.understood(for: task),
                           problem: sentenceProblem,
                           onUndo: undoSentence,
                           onChange: changeSentence)
        }
    }



    private var savedSentenceTask: TideTask? {
        state.bannerTask(in: library.tasks)
    }


    private func undoSentence() {
        guard let id = state.savedSentenceTaskId else { return }
        do {
            try library.undoSentence(taskId: id)
            sentenceProblem = nil
            state.sentenceUndone()
        } catch {
            sentenceProblem = "Rückgängig ging nicht: \(error)"
        }
    }



    private func changeSentence() {
        guard let id = state.savedSentenceTaskId else { return }
        sentenceProblem = nil
        editingTaskId = id
        state.savedSentenceOpened()
        state.select(.add)
    }

    private var colorScheme: ColorScheme? {
        switch state.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }




    @ViewBuilder
    private func tabItem(for tab: ShellTab) -> some View {
        Label {
            Text(barTitle(for: tab))
        } icon: {
            Image(systemName: tab.symbolName)
        }
        .accessibilityLabel(Text(tab.accessibilityLabel))
    }






    private func barTitle(for tab: ShellTab) -> String {
        #if os(macOS)
        tab.title.isEmpty ? tab.accessibilityLabel : tab.title
        #else
        tab.title
        #endif
    }

    @ViewBuilder
    private func screen(for tab: ShellTab) -> some View {
        switch tab {
        case .tasks:
            TasksScreen(defaults: defaults)
        case .more:
            MoreScreen(appearance: appearanceBinding, path: $morePath, defaults: defaults)
        case .calendar:
            CalendarScreen(defaults: defaults)
        case .add:

            Color.clear
        default:
            EmptyScreen(tab: tab)
        }
    }

    private var appearanceBinding: Binding<Appearance> {
        Binding(get: { state.appearance }, set: { state.setAppearance($0, in: defaults) })
    }
}


struct EmptyScreen: View {
    let tab: ShellTab

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label(tab.title, systemImage: tab.symbolName)
            } description: {
                Text(tab.emptyText ?? "")
            }
            .navigationTitle(tab.title)
        }
    }
}


enum MoreRoute: Hashable {

    case areas

    case kinds

    case area(UUID?)

    case kind(UUID?)
}



struct MoreScreen: View {
    @Binding var appearance: Appearance
    @Binding var path: [MoreRoute]
    let defaults: ShellDefaults

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    NavigationLink(value: MoreRoute.areas) { Text("Bereiche") }
                        .accessibilityIdentifier("more.areas")
                    NavigationLink(value: MoreRoute.kinds) { Text("Arten") }
                        .accessibilityIdentifier("more.kinds")
                } header: {
                    Text("Deine Listen")
                }

                Section {
                    Picker("Erscheinungsbild", selection: $appearance) {
                        ForEach(Appearance.allCases, id: \.self) { value in
                            Text(Self.word(for: value)).tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("appearance.picker")
                } header: {
                    Text("Erscheinungsbild")
                } footer: {
                    Text("Gilt nur auf diesem Gerät.")
                }
            }
            .navigationTitle(ShellTab.more.title)
            .navigationDestination(for: MoreRoute.self) { route in
                switch route {
                case .areas: AreasScreen(defaults: defaults, path: $path)
                case .kinds: KindsScreen(path: $path)
                case .area(let id): AreaEditor(areaId: id)
                case .kind(let id): KindEditor(kindId: id)
                }
            }
        }
    }

    static func word(for appearance: Appearance) -> String {
        switch appearance {
        case .system: "System"
        case .light: "Hell"
        case .dark: "Dunkel"
        }
    }
}













struct AddSheet: View {

    let taskId: UUID?
    let onCancel: () -> Void


    let onSaved: (UUID) -> Void

    @Environment(Library.self) private var library
    @State private var sentence = ""
    @State private var problem: String?

    @FocusState private var fieldHasFocus: Bool

    var body: some View {
        NavigationStack {
            if taskId == nil {
                VStack(spacing: 0) {
                    sentenceField
                    Divider()
                    form
                }
            } else {
                form
            }
        }
    }

    private var form: some View {
        TaskForm(taskId: taskId, path: .constant([]), onCancel: onCancel)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("addSheet")
    }









    private var sentenceField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                TextField(SentenceWords.fieldPlaceholder, text: $sentence)
                    .textFieldStyle(.plain)
                    .submitLabel(.done)
                    .focused($fieldHasFocus)
                    .onSubmit(saveSentence)
                    .accessibilityIdentifier("add.field")
                Button(action: saveSentence) {
                    Label(SentenceWords.saveWord, systemImage: "arrow.up.circle.fill")
                        .labelStyle(.iconOnly)
                        .font(.title2)
                }
                .accessibilityIdentifier("add.save")
                .disabled(trimmedSentence.isEmpty)
            }
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .onAppear { fieldHasFocus = true }
    }

    private var trimmedSentence: String {
        sentence.trimmingCharacters(in: .whitespacesAndNewlines)
    }



    private func saveSentence() {
        let text = trimmedSentence
        guard !text.isEmpty else { return }
        do {
            let id = try library.saveSentence(text)
            sentence = ""
            problem = nil
            onSaved(id)
        } catch {
            problem = (error as? LocalizedError)?.errorDescription
                ?? "Der Satz konnte nicht gesichert werden: \(error)"
        }
    }
}
