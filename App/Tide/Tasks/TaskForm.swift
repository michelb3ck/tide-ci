import SwiftUI
import TideCore









struct TaskForm: View {
    let taskId: UUID?
    @Binding var path: [TaskRoute]

    var onCancel: (() -> Void)?

    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var draft = TaskDraft.empty(now: Date(), by: .device("unknown"))







    @State private var baseline = TaskDraft.empty(now: Date(), by: .device("unknown"))

    @State private var loaded = false
    @State private var kindSheetIsOpen = false
    @State private var areaSheetIsOpen = false





    @State private var repeatRule: RepeatRule?
    @State private var repeatSheetIsOpen = false
    @State private var hasDeadline = false
    @State private var deadline = Date()
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                TextField("Titel", text: $draft.title)
                    .accessibilityIdentifier("task.title")
            } header: {
                Text("Titel")
            }

            Section {



                Button { kindSheetIsOpen = true } label: {
                    HStack {
                        Text("Art")
                        Spacer()
                        Text(TaskWords.kindWord(for: draft.kindId, in: library.kinds))
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("task.kind")

                Button { areaSheetIsOpen = true } label: {
                    HStack {
                        Text("Bereich")
                        Spacer()
                        Text(KindDraft.areaWord(for: draft.areaId, in: library.areas))
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("task.area")
            } header: {
                Text("Einordnung")
            } footer: {
                Text("Eine neue Aufgabe landet im Bereich ihrer Art, bis du einen anderen wählst.")
            }

            Section {
                HStack {
                    Text("Dauer")
                    Spacer()


                    Text(TaskWords.duration(draft))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("task.duration.value")
                    Stepper("Dauer", value: durationBinding, in: 5...480, step: 5)
                        .labelsHidden()
                        .accessibilityIdentifier("task.duration")
                        .accessibilityValue(TaskWords.spokenDuration(draft))
                }
            } header: {
                Text("Dauer")
            } footer: {
                Text(draft.durationIsEstimate
                     ? "\(TaskWords.mark) heißt geschätzt. Stell die Dauer ein, dann merkt sich die Art deinen Wert."
                     : "Deine eigene Dauer, keine Schätzung.")
            }

            Section {
                Toggle("Frist", isOn: deadlineBinding)
                    .accessibilityIdentifier("task.deadline.on")
                if hasDeadline {
                    DatePicker("Frist", selection: deadlineValue)
                        .accessibilityIdentifier("task.deadline")
                    Toggle("Harte Frist", isOn: $draft.deadlineHard)
                        .accessibilityIdentifier("task.deadlineHard")
                }
            } header: {
                Text("Frist")
            } footer: {
                Text(draft.deadlineHard
                     ? "Harte Frist: die App warnt früher und deutlicher."
                     : "Weiche Frist: schön, wenn es bis dahin fertig ist.")
            }

            Section {
                Toggle("Wichtig", isOn: $draft.important)
                    .accessibilityIdentifier("task.important")
            } header: {
                Text("Wichtig")
            }

            repeatSection

            Section {
                ForEach(Array(draft.subSteps.enumerated()), id: \.offset) { index, step in
                    HStack {

                        Button {
                            subStepBinding(index).wrappedValue.toggle()
                        } label: {
                            Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(subStepWord(step, index))
                        .accessibilityIdentifier("task.substep.done.\(index)")
                        TextField("Teilschritt", text: subStepText(index))
                            .accessibilityIdentifier("task.substep.\(index)")
                    }
                }
                Button("Teilschritt hinzufügen") {
                    draft.subSteps.append(SubStep(text: "", done: false))
                }
                .accessibilityIdentifier("task.substep.add")
            } header: {
                Text("Teilschritte")
            }

            Section {



                TextField("Notiz", text: $draft.note)
                    .accessibilityIdentifier("task.note")
            } header: {
                Text("Notiz")
            }

            if let problem {
                Section {
                    Text(problem).foregroundStyle(.red)
                }
            }

            if taskId != nil {
                Section {
                    Button("Aufgabe löschen", role: .destructive, action: deleteTask)
                        .accessibilityIdentifier("task.delete")
                }
            }
        }
        .tideSettingsForm()
        .navigationTitle(taskId == nil ? "Neue Aufgabe" : "Aufgabe")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", action: save)
                    .accessibilityIdentifier("task.save")
                    .disabled(TaskDraft.prepared(draft).title.isEmpty)
            }
            if let onCancel {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", action: onCancel)
                        .accessibilityIdentifier("addSheet.cancel")
                }
            }
        }
        .sheet(isPresented: $repeatSheetIsOpen) { repeatSheet }
        .sheet(isPresented: $kindSheetIsOpen) { kindSheet }
        .sheet(isPresented: $areaSheetIsOpen) { areaSheet }
        .onAppear(perform: load)
    }













    @ViewBuilder
    private var repeatSection: some View {
        Section {
            Button { repeatSheetIsOpen = true } label: {
                HStack {
                    Text("Wiederholung")
                    Spacer()
                    Text(RepeatDraft.word(for: draft.repeatRuleId, in: formRules))
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("task.repeat")








            .accessibilityLabel("Wiederholung")
            .accessibilityValue(RepeatDraft.spokenWord(for: draft.repeatRuleId, in: formRules))

            if let rule = repeatRule, draft.repeatRuleId != nil {
                repeatParameters(rule)
                HStack {
                    Text("Vorlauf")
                    Spacer()
                    Text("\(rule.leadDays)")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("task.repeat.lead.value")
                    Stepper("Vorlauf", value: leadBinding,
                            in: RepeatDraft.stepperRange(RepeatDraft.leadDaysRange,
                                                         holding: rule.leadDays))
                        .labelsHidden()
                        .accessibilityIdentifier("task.repeat.lead")
                        .accessibilityValue(RepeatDraft.leadWord(rule.leadDays) ?? "Kein Vorlauf")
                }
            }
        } header: {
            Text("Wiederholung")
        } footer: {
            Text(repeatFooter)
        }
    }












    @ViewBuilder
    private func repeatParameters(_ rule: RepeatRule) -> some View {
        switch rule.type {
        case let .fixed(weekday, minuteOfDay):
            HStack {
                Text("Wochentag")
                Spacer()
                Text(RepeatDraft.weekdayWord(weekday))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("task.repeat.weekday.value")
                Stepper("Wochentag", value: weekdayBinding,
                        in: RepeatDraft.weekdayRange.lowerBound...RepeatDraft.weekdayRange.upperBound)
                    .labelsHidden()
                    .accessibilityIdentifier("task.repeat.weekday")
                    .accessibilityValue(RepeatDraft.weekdayWord(weekday))
            }
            DatePicker("Uhrzeit", selection: timeBinding(minuteOfDay),
                       displayedComponents: .hourAndMinute)
                .accessibilityIdentifier("task.repeat.time")
        case let .sinceDone(intervalDays):
            HStack {
                Text("Abstand")
                Spacer()
                Text(RepeatDraft.dayCountWord(intervalDays))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("task.repeat.interval.value")
                Stepper("Abstand", value: intervalBinding,
                        in: RepeatDraft.stepperRange(RepeatDraft.intervalDaysRange,
                                                     holding: intervalDays))
                    .labelsHidden()
                    .accessibilityIdentifier("task.repeat.interval")
                    .accessibilityValue(RepeatDraft.dayCountWord(intervalDays))
            }
        case let .countPerPeriod(count, periodDays):
            HStack {
                Text("Anzahl")
                Spacer()
                Text("\(count)")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("task.repeat.count.value")
                Stepper("Anzahl", value: countBinding,
                        in: RepeatDraft.stepperRange(RepeatDraft.countRange, holding: count))
                    .labelsHidden()
                    .accessibilityIdentifier("task.repeat.count")
                    .accessibilityValue(RepeatDraft.countWord(count))
            }
            HStack {
                Text("Zeitraum")
                Spacer()
                Text(RepeatDraft.dayCountWord(periodDays))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("task.repeat.period.value")
                Stepper("Zeitraum", value: periodBinding,
                        in: RepeatDraft.stepperRange(RepeatDraft.periodDaysRange,
                                                     holding: periodDays))
                    .labelsHidden()
                    .accessibilityIdentifier("task.repeat.period")
                    .accessibilityValue(RepeatDraft.dayCountWord(periodDays))
            }
        }
    }








    private var repeatFooter: String {
        RepeatDraft.footer(for: draft.repeatRuleId, in: formRules)
    }







    private var formRules: [RepeatRule] {
        guard let repeatRule else { return library.repeatRules }
        return [repeatRule] + library.repeatRules.filter { $0.meta.id != repeatRule.meta.id }
    }














    private func chooseRepeat(_ choice: RepeatDraft.Choice) {
        repeatSheetIsOpen = false








        let now: RepeatDraft.Choice? = draft.repeatRuleId == nil
            ? RepeatDraft.Choice.none
            : repeatRule.map { RepeatDraft.choice(of: $0) }
        guard choice != now else { return }
        guard choice != .none else {
            draft.repeatRuleId = nil                
            return
        }





        if let kept = repeatRule, RepeatDraft.choice(of: kept) == choice {
            draft.repeatRuleId = kept.meta.id
            return
        }
        let lead = repeatRule?.leadDays ?? 0
        var made = RepeatDraft.empty(choice, id: repeatRule?.meta.id ?? UUID(), now: Date(),
                                     by: .device(library.deviceId))
        made?.leadDays = lead
        repeatRule = made
        draft.repeatRuleId = made?.meta.id
    }



    private func setRepeat(_ change: (inout RepeatRule) -> Void) {
        guard var rule = repeatRule else { return }
        change(&rule)
        repeatRule = RepeatDraft.prepared(rule)
    }

    private var leadBinding: Binding<Int> {
        Binding(get: { repeatRule?.leadDays ?? 0 },
                set: { value in setRepeat { $0.leadDays = value } })
    }

    private var weekdayBinding: Binding<Int> {
        Binding(get: {
            if case let .fixed(weekday, _) = repeatRule?.type { return weekday }
            return RepeatDraft.weekdayRange.lowerBound
        }, set: { value in
            setRepeat { rule in
                if case let .fixed(_, minute) = rule.type {
                    rule.type = .fixed(isoWeekday: value, minuteOfDay: minute)
                }
            }
        })
    }









    private func timeBinding(_ minuteOfDay: Int) -> Binding<Date> {
        Binding(get: { RepeatDraft.pickerDate(forMinuteOfDay: minuteOfDay, near: Date(),
                                              calendar: .current) },
                set: { picked in
                    let minute = RepeatDraft.minuteOfDay(of: picked, calendar: .current)
                    setRepeat { rule in
                        if case let .fixed(weekday, _) = rule.type {
                            rule.type = .fixed(isoWeekday: weekday, minuteOfDay: minute)
                        }
                    }
                })
    }

    private var intervalBinding: Binding<Int> {
        Binding(get: {
            if case let .sinceDone(days) = repeatRule?.type { return days }
            return RepeatDraft.intervalDaysRange.lowerBound
        }, set: { value in setRepeat { $0.type = .sinceDone(intervalDays: value) } })
    }

    private var countBinding: Binding<Int> {
        Binding(get: {
            if case let .countPerPeriod(count, _) = repeatRule?.type { return count }
            return RepeatDraft.countRange.lowerBound
        }, set: { value in
            setRepeat { rule in
                if case let .countPerPeriod(_, periodDays) = rule.type {
                    rule.type = .countPerPeriod(count: value, periodDays: periodDays)
                }
            }
        })
    }

    private var periodBinding: Binding<Int> {
        Binding(get: {
            if case let .countPerPeriod(_, periodDays) = repeatRule?.type { return periodDays }
            return RepeatDraft.periodDaysRange.lowerBound
        }, set: { value in
            setRepeat { rule in
                if case let .countPerPeriod(count, _) = rule.type {
                    rule.type = .countPerPeriod(count: count, periodDays: value)
                }
            }
        })
    }




    private var repeatSheet: some View {
        NavigationStack {
            List {
                ForEach(RepeatDraft.Choice.allCases, id: \.self) { choice in
                    Button(RepeatDraft.word(for: choice)) { chooseRepeat(choice) }
                        .accessibilityIdentifier("task.repeat.choice.\(choice.rawValue)")
                }
            }
            .navigationTitle("Wiederholung wählen")
            .tideSheetSize()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { repeatSheetIsOpen = false }
                        .accessibilityIdentifier("task.repeat.cancel")
                }
            }
        }
    }



    private var kindSheet: some View {
        NavigationStack {
            List {
                Button("Keine Art") { chooseKind(nil) }
                    .accessibilityIdentifier("task.kind.none")
                ForEach(library.kinds, id: \.meta.id) { kind in
                    Button(kind.name) { chooseKind(kind.meta.id) }
                }
            }
            .navigationTitle("Art wählen")
            .tideSheetSize()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { kindSheetIsOpen = false }
                        .accessibilityIdentifier("task.kind.cancel")
                }
            }
        }
    }

    private var areaSheet: some View {
        NavigationStack {
            List {
                Button("Kein Bereich") { chooseArea(nil) }
                    .accessibilityIdentifier("task.area.none")
                ForEach(library.areas, id: \.meta.id) { area in
                    Button(area.name) { chooseArea(area.meta.id) }
                }
            }
            .navigationTitle("Bereich wählen")
            .tideSheetSize()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { areaSheetIsOpen = false }
                        .accessibilityIdentifier("task.area.cancel")
                }
            }
        }
    }




    private var durationBinding: Binding<Int> {
        Binding(get: { draft.durationMin }, set: { setDuration($0) })
    }

    private func setDuration(_ minutes: Int) {
        let correction = TaskDraft.correct(baseline, to: minutes,
                                           of: kindRecord(for: baseline.kindId))
        draft.durationMin = correction.task.durationMin
        draft.durationIsEstimate = correction.task.durationIsEstimate
    }






    private func subStepWord(_ step: SubStep, _ index: Int) -> String {
        let text = step.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let what = text.isEmpty ? "Teilschritt \(index + 1)" : text
        return "\(what): \(step.done ? "erledigt" : "offen")"
    }



    private var deadlineBinding: Binding<Bool> {
        Binding(get: { hasDeadline }, set: { wanted in
            hasDeadline = wanted
            if wanted {
                draft.deadline = deadline
            } else {
                draft.deadline = nil
                draft.deadlineHard = false
            }
        })
    }

    private var deadlineValue: Binding<Date> {
        Binding(get: { deadline }, set: { deadline = $0; draft.deadline = $0 })
    }

    private func subStepBinding(_ index: Int) -> Binding<Bool> {
        Binding(get: { draft.subSteps.indices.contains(index) ? draft.subSteps[index].done : false },
                set: { if draft.subSteps.indices.contains(index) { draft.subSteps[index].done = $0 } })
    }

    private func subStepText(_ index: Int) -> Binding<String> {
        Binding(get: { draft.subSteps.indices.contains(index) ? draft.subSteps[index].text : "" },
                set: { if draft.subSteps.indices.contains(index) { draft.subSteps[index].text = $0 } })
    }

    private func chooseKind(_ kindId: UUID?) {



        guard kindId != draft.kindId else {
            kindSheetIsOpen = false
            return
        }
        let previous = kindRecord(for: draft.kindId)
        draft = TaskDraft.withKind(kindRecord(for: kindId), draft, previous: previous)



        baseline = draft
        kindSheetIsOpen = false
    }

    private func chooseArea(_ areaId: UUID?) {
        draft.areaId = areaId
        baseline.areaId = areaId
        areaSheetIsOpen = false
    }

    private func kindRecord(for kindId: UUID?) -> Kind? {
        kindId.flatMap { id in library.kinds.first { $0.meta.id == id } }
    }



    private func load() {
        guard !loaded else { return }
        loaded = true
        if let taskId, let task = library.tasks.first(where: { $0.meta.id == taskId }) {
            draft = task
        } else {
            draft = TaskDraft.empty(now: Date(), by: .device(library.deviceId))
        }
        baseline = draft







        repeatRule = draft.repeatRuleId.flatMap { id in
            library.repeatRules.first { $0.meta.id == id && !$0.meta.deleted }
        }
        hasDeadline = draft.deadline != nil
        deadline = draft.deadline ?? Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    }

    private func save() {
        let prepared = TaskDraft.prepared(draft)



        let problems = TaskDraft.problems(prepared)
            + (prepared.repeatRuleId == nil ? [] : (repeatRule.map { RepeatDraft.problems(RepeatDraft.prepared($0)) } ?? []))
        guard problems.isEmpty else {
            problem = "Die Aufgabe ist so nicht speicherbar: \(problems.joined(separator: ", "))"
            return
        }
        do {






            let lesson = TaskDraft.correct(baseline, to: prepared.durationMin,
                                           of: kindRecord(for: prepared.kindId)).kind



            let rule = prepared.repeatRuleId == nil ? nil : repeatRule.map(RepeatDraft.prepared)
            try library.save(prepared, rule: rule, teaching: lesson)
            finish()
        } catch {
            problem = "Die Aufgabe konnte nicht gesichert werden: \(error)"
        }
    }

    private func deleteTask() {
        do {
            try library.delete(draft)


            path.removeAll()
            if let onCancel { onCancel() }
        } catch {
            problem = "Die Aufgabe konnte nicht gelöscht werden: \(error)"
        }
    }

    private func finish() {
        if let onCancel {
            onCancel()                      
        } else {
            dismiss()
        }
    }
}
