import SwiftUI
import TideCore





















struct TaskWeekView<Row: View>: View {
    let week: TaskWeek
    let timeZoneId: String


    let hasRoomForColumns: Bool

    let row: (TaskCard) -> Row
    let onPrev: () -> Void
    let onNext: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            Group {
                if hasRoomForColumns {
                    columnLayout
                } else {
                    sectionLayout
                }
            }
        }


        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.week")
    }













    private var header: some View {
        HStack {
            Button(action: onPrev) { Label("Woche zurück", systemImage: "chevron.left") }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("tasks.week.prev")
            Spacer()
            Text(weekRange)
                .font(.headline)
                .accessibilityIdentifier("tasks.week.title")
            Spacer()
            Button(action: onNext) { Label("Woche vor", systemImage: "chevron.right") }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("tasks.week.next")
        }
        .padding(.horizontal)
    }






    private var weekRange: String {
        guard let first = week.days.first, let last = week.days.last else { return "" }
        return CalendarWords.weekRange(from: first.dayStart, to: last.dayStart,
                                       timeZoneId: timeZoneId)
    }




    private var sectionLayout: some View {
        List {
            ForEach(week.days, id: \.dayStart) { day in
                Section {
                    dayContent(day)
                } header: {
                    dayHeader(day)
                }
            }
            if !week.someday.isEmpty {
                Section {
                    ForEach(week.someday, id: \.taskId) { card in
                        row(card)
                    }
                } header: {
                    somedayHeader
                }
            }
        }
    }



















    private var columnLayout: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 16) {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(week.days, id: \.dayStart) { day in
                            VStack(alignment: .leading, spacing: 8) {
                                dayHeader(day)
                                dayContent(day)
                                Spacer(minLength: 0)
                            }
                            .frame(width: 280, alignment: .leading)




                            .accessibilityElement(children: .contain)
                        }
                    }
                    .padding(.horizontal)



                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("tasks.week.columns")
                }
                if !week.someday.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        somedayHeader
                        ForEach(week.someday, id: \.taskId) { card in
                            row(card)
                            Divider()
                        }
                    }
                    .padding(.horizontal)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("tasks.week.someday.tray")
                }
            }
            .padding(.vertical)
        }
    }








    private func dayHeader(_ day: TaskWeekDay) -> some View {
        HStack {
            Text(CalendarWords.weekdayAndDay(day.dayStart, timeZoneId: timeZoneId))
                .accessibilityIdentifier("tasks.week.day.\(key(day))")
                .accessibilityLabel(spokenDayHeader(day))
            Spacer()

        }
        .accessibilityElement(children: .contain)
    }








    @ViewBuilder
    private func dayContent(_ day: TaskWeekDay) -> some View {
        if day.cards.isEmpty && day.events.isEmpty {


            Text("Nichts geplant.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("tasks.week.day.\(key(day)).empty")
        } else {
            ForEach(day.events, id: \.source) { event in
                eventRow(event)
            }
            ForEach(day.cards, id: \.taskId) { card in
                row(card)
            }
        }
    }











    private func eventRow(_ event: CalendarItem) -> some View {
        HStack(spacing: 8) {
            Text(event.isAllDay ? "ganztägig"
                                : CalendarWords.time(event.start, timeZoneId: timeZoneId))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)






            Text(event.title)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tasks.week.event.\(CalendarWords.sourceKey(event.source))")
    }








    private var somedayHeader: some View {
        Text("Irgendwann (\(week.someday.count))")
            .accessibilityIdentifier("tasks.week.someday")
            .accessibilityLabel(spokenSomedayHeader)
    }

    private var spokenSomedayHeader: String {
        let count = week.someday.count
        return "Irgendwann, \(count) \(count == 1 ? "Aufgabe" : "Aufgaben")"
    }



    private func key(_ day: TaskWeekDay) -> String {
        CalendarScreen.key(day.dayStart, timeZoneId: timeZoneId)
    }




    private func spokenDayHeader(_ day: TaskWeekDay) -> String {
        let count = day.cards.count + day.events.count
        let what = count == 1 ? "1 Eintrag" : "\(count) Einträge"
        return "\(CalendarWords.dayTitle(day.dayStart, timeZoneId: timeZoneId)), \(what)"
    }
}
