import SwiftUI
import TideCore









struct TaskDetails: View {
    let taskId: UUID
    @Binding var path: [TaskRoute]

    @Environment(Library.self) private var library
    @State private var problem: String?

    var body: some View {
        Form {
            if let task {
                Section {
                    row("Art", TaskWords.kindWord(for: task.kindId, in: library.kinds))
                    row("Bereich", KindDraft.areaWord(for: task.areaId, in: library.areas))
                } header: {
                    Text("Einordnung")
                }

                Section {
                    HStack {
                        Text("Dauer")
                        Spacer()



                        Text(TaskWords.duration(task))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("task.details.duration")
                            .accessibilityLabel(Text(TaskWords.spokenDurationRow(task)))
                    }
                } header: {
                    Text("Dauer")
                }

                if let deadline = task.deadline {
                    Section {
                        row("Frist", deadline.formatted(date: .abbreviated, time: .shortened))
                        row("Art der Frist", task.deadlineHard ? "hart" : "weich")
                    } header: {
                        Text("Frist")
                    }
                }

                if task.important {
                    Section {
                        Text("Wichtig")
                    }
                }

                Section {
                    HStack {
                        Text("Wiederholung")
                        Spacer()


                        Text(RepeatDraft.word(for: task.repeatRuleId, in: library.repeatRules))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("task.details.repeat")
                            .accessibilityLabel(Text("Wiederholung: "
                                + RepeatDraft.spokenWord(for: task.repeatRuleId, in: library.repeatRules)))
                    }
                    if let rule = library.repeatRules.first(where: { $0.meta.id == task.repeatRuleId }),
                       let lead = RepeatDraft.leadWord(rule.leadDays) {
                        Text(lead)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("task.details.repeat.lead")
                    }
                } header: {
                    Text("Wiederholung")
                }





                if let group = TaskDraft.groupWord(for: task) {
                    Section {
                        HStack {




                            Text("Aufteilung")
                            Spacer()
                            Text(group)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("task.details.group")
                                .accessibilityLabel(Text(TaskDraft.spokenGroupWord(for: task) ?? group))
                        }
                    }
                }

                if !task.subSteps.isEmpty {
                    Section {
                        ForEach(Array(task.subSteps.enumerated()), id: \.offset) { _, step in
                            HStack {
                                Text(step.text)
                                Spacer()
                                Text(step.done ? "erledigt" : "offen")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        Text("Teilschritte")
                    }
                }

                if !task.note.isEmpty {
                    Section {
                        Text(task.note)
                    } header: {
                        Text("Notiz")
                    }
                }

                if let problem {
                    Section {
                        Text(problem).foregroundStyle(.red)
                    }
                }

                Section {
                    Button("Erledigt") { markDone(task) }
                        .accessibilityIdentifier("task.details.done")
                }
            } else {

                Text("Diese Aufgabe gibt es nicht mehr.")
                    .foregroundStyle(.secondary)
            }
        }
        .tideSettingsForm()
        .navigationTitle(task?.title ?? "Aufgabe")
        .toolbar {
            if task != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Ändern") { path.append(.form(taskId)) }
                        .accessibilityIdentifier("task.details.edit")
                }
            }
        }
    }

    private var task: TideTask? {
        library.tasks.first { $0.meta.id == taskId }
    }

    @ViewBuilder
    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }



    private func markDone(_ task: TideTask) {
        var done = task
        done.status = .done
        do {
            try library.save(done)
            path.removeAll()            
        } catch {
            problem = "Die Aufgabe konnte nicht abgehakt werden: \(error)"
        }
    }
}
