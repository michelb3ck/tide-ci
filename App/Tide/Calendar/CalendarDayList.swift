import SwiftUI
import TideCore









struct CalendarDayList: View {
    let day: CalendarDay
    let timeZoneId: String
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(CalendarWords.dayTitle(day.dayStart, timeZoneId: timeZoneId))
                        .font(.headline)
                        .accessibilityIdentifier("calendar.daylist.title")


                    Text(CalendarWords.free(day.load.freeMinutes))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("calendar.daylist.free")
                }
                Spacer()
                Button("Tagesansicht", action: onOpen)
                    .accessibilityIdentifier("calendar.daylist.open")
            }

            VStack(alignment: .leading, spacing: 0) {
                if isEmpty {
                    Text("Nichts geplant.")
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                        .accessibilityIdentifier("calendar.daylist.empty")
                } else {
                    ForEach(day.allDay, id: \.source) { item in
                        row(item, allDay: true)
                    }
                    ForEach(day.timed, id: \.source) { item in
                        row(item, allDay: false)
                    }
                    ForEach(day.deadlines, id: \.taskId) { deadline in
                        deadlineRow(deadline)
                    }
                }
            }






            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("calendar.daylist")
        }
    }



    private var isEmpty: Bool {
        day.allDay.isEmpty && day.timed.isEmpty && day.deadlines.isEmpty
    }



    private func row(_ item: CalendarItem, allDay: Bool) -> some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                if item.hasBox {
                    Image(systemName: "square")
                        .accessibilityHidden(true)      
                }
                Text(allDay ? "ganztägig" : CalendarWords.time(item.start, timeZoneId: timeZoneId))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(item.title)
                if item.isPinned { Text("fest").font(.caption2).foregroundStyle(.secondary) }
                if item.isEstimate { Text("≈").font(.caption2).foregroundStyle(.secondary) }
                Spacer()
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(spoken(item, allDay: allDay)))
    }









    private func deadlineRow(_ deadline: DayDeadline) -> some View {
        Button(action: onOpen) {
            HStack {
                Text(CalendarWords.deadline(deadline, timeZoneId: timeZoneId))
                    .foregroundStyle(deadline.isHard ? .red : .primary)
                Spacer()
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }



    private func spoken(_ item: CalendarItem, allDay: Bool) -> String {
        var parts: [String] = []
        parts.append(allDay ? "ganztägig" : CalendarWords.time(item.start, timeZoneId: timeZoneId))
        parts.append(item.title)
        if item.hasBox { parts.append("zum Abhaken") }
        if item.isPinned { parts.append("feste Zeit") }
        if item.isEstimate { parts.append("ungefähre Dauer") }
        return parts.joined(separator: ", ")
    }
}
