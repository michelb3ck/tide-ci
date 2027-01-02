import SwiftUI
import TideCore






struct KindsScreen: View {
    @Binding var path: [MoreRoute]

    @Environment(Library.self) private var library

    var body: some View {
        Form {
            Section {
                ForEach(library.kinds, id: \.meta.id) { kind in
                    NavigationLink(value: MoreRoute.kind(kind.meta.id)) {
                        VStack(alignment: .leading) {
                            Text(kind.name)
                            Text(subtitle(for: kind))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Arten")
            }
        }
        .tideSettingsForm()
        .navigationTitle("Arten")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Neue Art") { path.append(.kind(nil)) }
                    .accessibilityIdentifier("kinds.add")
            }
        }
    }


    private func subtitle(for kind: Kind) -> String {
        let area = kind.defaultAreaId
            .flatMap { id in library.areas.first { $0.meta.id == id } }?.name
        return [area, "\(kind.defaultDurationMin) Min", kind.isRoutine ? "Routine" : nil]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}
