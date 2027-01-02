import SwiftUI
import TideCore












struct AreasScreen: View {
    let defaults: ShellDefaults


    @Binding var path: [MoreRoute]

    @Environment(Library.self) private var library
    @State private var filter: AreaFilter?
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                ForEach(library.areas, id: \.meta.id) { area in
                    NavigationLink(value: MoreRoute.area(area.meta.id)) {
                        HStack {
                            Circle()
                                .fill(Color(tideHex: area.color))
                                .frame(width: 20, height: 20)
                                .accessibilityHidden(true)
                            Text(area.name)
                        }
                    }
                }
            } header: {
                Text("Bereiche")
            }

            Section {
                ForEach(library.areas, id: \.meta.id) { area in
                    Toggle("\(area.name) anzeigen", isOn: visibility(of: area))
                        .accessibilityIdentifier("area.visible.\(area.meta.id.uuidString.lowercased())")
                }
            } header: {
                Text("Auf diesem Gerät anzeigen")
            } footer: {
                Text("Gilt nur auf diesem Gerät.")
            }

            if let problem {
                Section {
                    Text(problem).foregroundStyle(.red)
                }
            }
        }
        .tideSettingsForm()
        .navigationTitle("Bereiche")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {

                Button("Neuer Bereich") { path.append(.area(nil)) }
                    .accessibilityIdentifier("areas.add")
            }
        }
        .onAppear { if filter == nil { filter = AreaFilter(defaults: defaults) } }
    }





    private func visibility(of area: Area) -> Binding<Bool> {
        Binding(
            get: { (filter ?? AreaFilter(defaults: defaults)).isVisible(area) },
            set: { shown in
                var current = filter ?? AreaFilter(defaults: defaults)
                current.setVisible(shown, for: area.meta.id, in: defaults)
                filter = current
            }
        )
    }
}
