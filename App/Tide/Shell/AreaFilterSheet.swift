import SwiftUI
import TideCore










struct AreaFilterSheet: View {



    let prefix: String
    let areas: [Area]
    let defaults: ShellDefaults
    let onDone: () -> Void



    @State private var filter: AreaFilter?

    var body: some View {
        NavigationStack {
            List {
                ForEach(areas, id: \.meta.id) { area in


                    Toggle("\(area.name) anzeigen", isOn: visibility(of: area))
                        .accessibilityIdentifier("\(prefix).\(area.meta.id.uuidString.lowercased())")
                }
            }
            .accessibilityIdentifier("\(prefix).sheet")
            .navigationTitle("Bereiche anzeigen")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig", action: onDone)
                        .accessibilityIdentifier("\(prefix).done")
                }
            }
            .onAppear { if filter == nil { filter = AreaFilter(defaults: defaults) } }
        }






        .tideSheetSize()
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
