import SwiftUI
import TideCore









struct KindEditor: View {
    let kindId: UUID?

    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var draft = KindDraft.empty(now: Date(), by: .device("unknown"))
    @State private var tickBeforeRoutine = false
    @State private var loaded = false
    @State private var areaSheetIsOpen = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $draft.name)
                    .accessibilityIdentifier("kind.name")
            } header: {
                Text("Name")
            }

            Section {


                Button {
                    areaSheetIsOpen = true
                } label: {
                    HStack {
                        Text("Bereich")
                        Spacer()
                        Text(areaName).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("kind.area")
            } header: {
                Text("Bereich")
            } footer: {
                Text("Neue Aufgaben dieser Art landen in diesem Bereich.")
            }

            Section {
                Toggle("Routine", isOn: routine)
                    .accessibilityIdentifier("kind.isRoutine")
                Toggle("Abhaken nötig", isOn: $draft.needsTick)
                    .accessibilityIdentifier("kind.needsTick")
                    .disabled(draft.isRoutine)


                Toggle("Stumm", isOn: $draft.notifySilent)
                    .accessibilityIdentifier("kind.notifySilent")
            } header: {
                Text("Erledigen")
            } footer: {
                Text(draft.isRoutine
                     ? "Eine Routine gilt als erledigt, wenn ihr Block unverschoben vorbei ist. Sie braucht keinen Haken."
                     : "Abhaken nötig: erst erledigt, wenn du es sagst.")
            }

            Section {
                HStack {
                    Text("Dauer")
                    Spacer()
                    Text("\(draft.defaultDurationMin) Min")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("kind.duration.value")
                    Stepper("Dauer", value: $draft.defaultDurationMin, in: 5...480, step: 5)
                        .labelsHidden()
                        .accessibilityIdentifier("kind.duration")


                        .accessibilityValue("\(draft.defaultDurationMin) Min")
                }
                Picker("Unterwegs möglich", selection: $draft.onTheWayNeed) {
                    ForEach(OnTheWayNeed.allCases, id: \.self) { need in
                        Text(Self.word(for: need)).tag(need)
                    }
                }
                .accessibilityIdentifier("kind.onTheWayNeed")
            } header: {
                Text("Dauer und Weg")
            } footer: {
                Text("Unterwegs möglich sagt, was diese Art braucht, um während einer Fahrt erledigt zu werden.")
            }

            if let problem {
                Section {
                    Text(problem).foregroundStyle(.red)
                }
            }

            if kindId != nil {
                Section {
                    Button("Art löschen", role: .destructive, action: deleteKind)
                        .accessibilityIdentifier("kind.delete")
                }
            }
        }
        .tideSettingsForm()
        .navigationTitle(kindId == nil ? "Neue Art" : "Art")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", action: save)
                    .accessibilityIdentifier("kind.save")
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .sheet(isPresented: $areaSheetIsOpen) { areaSheet }
        .onAppear(perform: load)
    }



    private var areaSheet: some View {
        NavigationStack {
            List {
                Button("Kein Bereich") { choose(nil) }
                    .accessibilityIdentifier("kind.area.none")
                ForEach(library.areas, id: \.meta.id) { area in
                    Button(area.name) { choose(area.meta.id) }
                }
            }
            .navigationTitle("Bereich wählen")
            .tideSheetSize()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { areaSheetIsOpen = false }
                        .accessibilityIdentifier("kind.area.cancel")
                }
            }
        }
    }








    private var areaName: String {
        KindDraft.areaWord(for: draft.defaultAreaId, in: library.areas)
    }




    private var routine: Binding<Bool> {
        Binding(
            get: { draft.isRoutine },
            set: { isRoutine in
                if isRoutine { tickBeforeRoutine = draft.needsTick }
                draft = KindDraft.withRoutine(isRoutine, draft, tickBeforeRoutine: tickBeforeRoutine)
            }
        )
    }

    private func choose(_ areaId: UUID?) {
        draft.defaultAreaId = areaId
        areaSheetIsOpen = false
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let kindId, let kind = library.kinds.first(where: { $0.meta.id == kindId }) {
            draft = kind
        }
        tickBeforeRoutine = draft.needsTick
    }

    private func save() {
        do {


            try library.save(KindDraft.prepared(draft))
            dismiss()
        } catch {
            problem = "Die Art konnte nicht gesichert werden: \(error)"
        }
    }

    private func deleteKind() {
        do {
            try library.delete(draft)
            dismiss()
        } catch {
            problem = "Die Art konnte nicht gelöscht werden: \(error)"
        }
    }

    static func word(for need: OnTheWayNeed) -> String {
        switch need {
        case .none: "gar nicht"
        case .handsfree: "freihändig"
        case .phone: "am Telefon"
        case .reading: "lesend"
        }
    }
}
