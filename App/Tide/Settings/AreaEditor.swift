import SwiftUI
import TideCore








enum AreaPalette {

    static let colors: [(word: String, hex: String)] = [
        ("Blau", "#3366CC"),            
        ("Orange", "#E07A2F"),          
        ("Grün", "#2E9E6B"),            
        ("Violett", "#B5558F"),         
        ("Rot", "#C8443C"),
        ("Türkis", "#2C8C9E"),
        ("Gelb", "#C9992B"),
        ("Grau", "#6B7280")
    ]




    static func isChosen(_ hex: String, in color: String) -> Bool {
        hex.caseInsensitiveCompare(color) == .orderedSame
    }
}

extension Color {


    init(tideHex hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else {
            self = .gray
            return
        }
        self = Color(.sRGB,
                     red: Double((value >> 16) & 0xFF) / 255,
                     green: Double((value >> 8) & 0xFF) / 255,
                     blue: Double(value & 0xFF) / 255)
    }
}







struct AreaEditor: View {

    let areaId: UUID?

    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var draft = AreaEditor.empty()
    @State private var loaded = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $draft.name)
                    .accessibilityIdentifier("area.name")
            } header: {
                Text("Name")
            }

            Section {
                ForEach(AreaPalette.colors, id: \.word) { entry in
                    Button {
                        draft.color = entry.hex
                    } label: {
                        HStack {
                            Circle()
                                .fill(Color(tideHex: entry.hex))
                                .frame(width: 20, height: 20)
                                .accessibilityHidden(true)
                            Text(entry.word)
                            Spacer()
                            if AreaPalette.isChosen(entry.hex, in: draft.color) {
                                Text("gewählt").foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityIdentifier("area.color.\(entry.word)")
                }
            } header: {
                Text("Farbe")
            }

            Section {
                Toggle("Hier darf geplant werden", isOn: $draft.allowPlacement)
                    .accessibilityIdentifier("area.allowPlacement")
                Toggle("Darf verschoben werden", isOn: $draft.allowMove)
                    .accessibilityIdentifier("area.allowMove")
            } header: {
                Text("Planung")
            } footer: {
                Text("Ohne Planung legt Tide hier keine Blöcke an.")
            }

            Section {
                Toggle("Termine melden", isOn: $draft.notifyEvents)
                    .accessibilityIdentifier("area.notifyEvents")
                Toggle("Aufgaben melden", isOn: $draft.notifyTasks)
                    .accessibilityIdentifier("area.notifyTasks")
                numberRow("Vorlauf", value: $draft.notifyLeadMin, range: 0...120, step: 5,
                          unit: "Min", identifier: "area.notifyLeadMin")
                numberRow("Puffer vor dem Start", value: $draft.startBufferMin, range: 0...120, step: 5,
                          unit: "Min", identifier: "area.startBufferMin")
            } header: {
                Text("Hinweise")
            }

            if let problem {
                Section {
                    Text(problem).foregroundStyle(.red)
                }
            }

            if areaId != nil {
                Section {
                    Button("Bereich löschen", role: .destructive, action: deleteArea)
                        .accessibilityIdentifier("area.delete")
                } footer: {
                    Text("Arten, die diesen Bereich als Standard hatten, haben danach keinen.")
                }
            }
        }
        .tideSettingsForm()
        .navigationTitle(areaId == nil ? "Neuer Bereich" : "Bereich")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", action: save)
                    .accessibilityIdentifier("area.save")
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear(perform: load)
    }



    @ViewBuilder
    private func numberRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int,
                           unit: String, identifier: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(value.wrappedValue) \(unit)")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("\(identifier).value")
            Stepper(title, value: value, in: range, step: step)
                .labelsHidden()
                .accessibilityIdentifier(identifier)



                .accessibilityValue("\(value.wrappedValue) \(unit)")
        }
    }



    private func load() {
        guard !loaded else { return }
        loaded = true
        if let areaId, let area = library.areas.first(where: { $0.meta.id == areaId }) {
            draft = area
        }
    }

    private func save() {
        do {
            var area = draft
            area.name = area.name.trimmingCharacters(in: .whitespaces)
            try library.save(area)
            dismiss()
        } catch {
            problem = "Der Bereich konnte nicht gesichert werden: \(error)"
        }
    }

    private func deleteArea() {
        do {
            try library.delete(draft)
            dismiss()
        } catch {
            problem = "Der Bereich konnte nicht gelöscht werden: \(error)"
        }
    }





    private static func empty() -> Area {
        Area(meta: RecordMeta(id: UUID(), createdAt: Date(), updatedAt: Date(),
                              updatedBy: .device("unknown"), version: 0, deleted: false),
             name: "", color: AreaPalette.colors[0].hex, sourceCalendarIds: [],
             visibleByDefault: true, allowPlacement: true, allowMove: true,
             notifyEvents: true, notifyTasks: true, notifyLeadMin: 10, startBufferMin: 0, members: [])
    }
}
