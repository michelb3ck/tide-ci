import SwiftUI
import TideCore










struct WeekList: View {
    let week: CalendarWeek
    let timeZoneId: String
    let onDay: (Date) -> Void
    let onPrev: () -> Void
    let onNext: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            List {
                ForEach(week.days, id: \.dayStart) { day in
                    Section {
                        if day.allDay.isEmpty && day.timed.isEmpty && day.deadlines.isEmpty {
                            Text("Nichts geplant.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(day.allDay, id: \.source) { row($0, day: day, allDay: true) }
                            ForEach(day.timed, id: \.source) { row($0, day: day, allDay: false) }
                            ForEach(day.deadlines, id: \.taskId) { deadline in
                                Button { onDay(day.dayStart) } label: {
                                    Text(CalendarWords.deadline(deadline, timeZoneId: timeZoneId))
                                        .foregroundStyle(deadline.isHard ? .red : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } header: {
                        dayHeader(day)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("week.list")
        }
    }

    private var header: some View {
        HStack {





            Button(action: onPrev) { Label("Woche zurück", systemImage: "chevron.left") }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("week.prev")
            Spacer()
            VStack(spacing: 2) {
                Text(CalendarWords.weekRange(week.days, timeZoneId: timeZoneId))
                    .font(.headline)
                    .accessibilityIdentifier("week.title")
                Text(CalendarWords.free(freeMinutes))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("week.free")
            }
            Spacer()
            Button(action: onNext) { Label("Woche vor", systemImage: "chevron.right") }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("week.next")
        }
        .padding(.horizontal)
    }



    private func dayHeader(_ day: CalendarDay) -> some View {
        let key = CalendarScreen.key(day.dayStart, timeZoneId: timeZoneId)
        return HStack {
            Button {
                onDay(day.dayStart)
            } label: {
                Text(CalendarWords.weekdayAndDay(day.dayStart, timeZoneId: timeZoneId))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("week.day.\(key)")
            Spacer()
            Text(CalendarWords.free(day.load.freeMinutes))
                .accessibilityIdentifier("week.day.\(key).free")
        }
        .accessibilityElement(children: .contain)
    }

    private func row(_ item: CalendarItem, day: CalendarDay, allDay: Bool) -> some View {
        Button {
            onDay(day.dayStart)
        } label: {
            HStack(spacing: 8) {
                Text(allDay ? "ganztägig" : CalendarWords.time(item.start, timeZoneId: timeZoneId))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(item.title)
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("week.item.\(CalendarWords.sourceKey(item.source))")
    }



    private var freeMinutes: Int {
        week.days.reduce(0) { $0 + $1.load.freeMinutes }
    }
}










struct LandscapeWeek: View {
    let week: CalendarWeek
    let timeZoneId: String
    let onDay: (Date) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 2) {
            ForEach(week.days, id: \.dayStart) { day in
                column(day)
            }
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("week.columns")
    }

    private func column(_ day: CalendarDay) -> some View {
        let key = CalendarScreen.key(day.dayStart, timeZoneId: timeZoneId)
        return VStack(alignment: .leading, spacing: 2) {
            Button {
                onDay(day.dayStart)
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(CalendarWords.weekdayAndDay(day.dayStart, timeZoneId: timeZoneId))
                        .font(.caption2)
                    LoadBar(fraction: day.load.fraction).frame(height: 3)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("week.day.\(key)")
            .accessibilityLabel(Text(CalendarWords.weekdayAndDay(day.dayStart, timeZoneId: timeZoneId)
                                     + ", " + CalendarWords.loadSentence(day.load)))







            ForEach(day.allDay, id: \.source) { item in
                itemBox(item.title, label: "ganztägig " + item.title, source: item.source)
            }
            ForEach(day.timed, id: \.source) { item in
                itemBox(item.title,
                        label: CalendarWords.time(item.start, timeZoneId: timeZoneId) + " " + item.title,
                        source: item.source)
            }
            ForEach(day.deadlines, id: \.taskId) { deadline in
                Text(CalendarWords.deadline(deadline, timeZoneId: timeZoneId))
                    .font(.caption2)
                    .lineLimit(2)
                    .padding(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(deadline.isHard ? .red : .primary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }




    private func itemBox(_ title: String, label: String, source: CalendarItem.Source) -> some View {
        Text(title)
            .font(.caption2)
            .lineLimit(2)
            .padding(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .accessibilityIdentifier("week.item.\(CalendarWords.sourceKey(source))")
            .accessibilityLabel(Text(label))
    }
}
