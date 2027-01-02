import SwiftUI
import TideCore














struct DayScreen: View {
    let dayStart: Date
    let defaults: ShellDefaults
    @Binding var path: [CalendarRoute]

    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var shown: Date?


    @State private var window = ScrollPosition()







    @State private var areaFilter: AreaFilter?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            dayName
            header
            weekStrip
            allDayLine
            deadlineLine
            grid
        }
        .padding(.horizontal)
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        #endif
        .onAppear { areaFilter = AreaFilter(defaults: defaults) }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {



                Button(CalendarWords.monthTitle(dayStart, timeZoneId: timeZoneId)) { dismiss() }
                    .accessibilityIdentifier("day.back")
            }
        }
    }









    private var dayName: some View {
        HStack(spacing: 8) {
            Text(CalendarWords.dayTitle(day.dayStart, timeZoneId: timeZoneId))
                .font(.title2).bold()
                .accessibilityIdentifier("day.title")
            Spacer(minLength: 0)
            dayArrows
        }
        .accessibilityElement(children: .contain)
    }






    private var dayArrows: some View {
        HStack(spacing: 4) {
            Button { move(-1) } label: { Label("Tag zur\u{00FC}ck", systemImage: "chevron.left") }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("day.prev")
            Button { move(1) } label: { Label("Tag vor", systemImage: "chevron.right") }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("day.next")
        }
    }

    private var header: some View {

        Text(CalendarWords.free(day.load.freeMinutes))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("day.free")
    }



    private var weekStrip: some View {
        HStack(spacing: 4) {
            ForEach(week.days, id: \.dayStart) { other in
                let key = CalendarScreen.key(other.dayStart, timeZoneId: timeZoneId)
                Button {
                    shown = other.dayStart
                } label: {
                    VStack(spacing: 1) {
                        Text(CalendarWords.weekdayShort(other.dayStart, timeZoneId: timeZoneId))
                            .font(.caption2)
                        Text(CalendarWords.dayNumber(other.dayStart, timeZoneId: timeZoneId))
                            .font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .background(other.dayStart == day.dayStart
                                ? Color.accentColor.opacity(0.18) : .clear)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("day.strip.\(key)")
                .accessibilityLabel(Text(CalendarWords.weekdayAndDay(other.dayStart,
                                                                     timeZoneId: timeZoneId)))
                .accessibilityAddTraits(other.dayStart == day.dayStart ? [.isButton, .isSelected]
                                                                       : .isButton)
            }
        }
    }






    private var allDayLine: some View {
        HStack(spacing: 6) {
            if day.allDay.isEmpty {
                Text("nichts ganztägig").font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(day.allDay, id: \.source) { item in
                    Text(item.title)
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary)
                        .clipShape(Capsule())
                        .accessibilityIdentifier("day.item.\(CalendarWords.sourceKey(item.source))")
                }
            }
            Spacer()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day.allday")
    }













    private var deadlineLine: some View {
        HStack(spacing: 6) {
            if day.deadlines.isEmpty {
                Text("keine Frist").font(.caption).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(day.deadlines, id: \.taskId) { deadline in
                        Text(CalendarWords.deadline(deadline, timeZoneId: timeZoneId))
                            .font(.caption)
                            .foregroundStyle(deadline.isHard ? .red : .primary)
                    }
                }
            }
            Spacer()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day.deadlines")
    }






















    private var grid: some View {
        GeometryReader { geo in
            let layout = CalendarViews.layout(day, height: geo.size.height)
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        hourLines(layout)
                        ForEach(layout.placed, id: \.item.source) { placed in
                            item(placed, in: layout, width: 1)
                        }
                    }








                    .frame(maxWidth: .infinity, minHeight: layout.totalHeight, maxHeight: layout.totalHeight,
                           alignment: .topLeading)





                    .accessibilityElement(children: .contain)
                    hourCaptionReserve
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("day.grid")
            }




















            .scrollPosition($window)
            .onAppear { window.scrollTo(y: layout.openOffset) }




            .simultaneousGesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        guard abs(dx) > 60, abs(dx) > 1.5 * abs(dy) else { return }
                        move(dx < 0 ? 1 : -1)
                    })
            .accessibilityIdentifier("day.scroll")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }






    private static let captionWidth: Double = 22






    private var hourCaptionReserve: some View {
        Text("24")
            .font(.caption2.monospacedDigit())
            .frame(width: Self.captionWidth, alignment: .trailing)
            .hidden()
            .accessibilityHidden(true)
    }





    private func hourLines(_ layout: DayLayout) -> some View {
        ForEach(layout.firstHour...layout.lastHour, id: \.self) { hour in




            HStack(alignment: .top, spacing: 4) {
                Text("\(hour)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: Self.captionWidth, alignment: .trailing)














                Rectangle().fill(.quaternary).frame(height: 0.5)
            }
            .offset(y: Double(hour - layout.firstHour) * layout.hourHeight)





            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("day.hour.\(hour)")
            .accessibilityLabel(Text("\(hour) Uhr"))
        }
    }



    private func item(_ placed: DayLayout.Placed, in layout: DayLayout, width: Double) -> some View {
        GeometryReader { geo in
            let gridWidth = geo.size.width - 26
            let columnWidth = gridWidth / Double(max(placed.columns, 1))
            Text(placed.item.title)
                .font(.caption)
                .lineLimit(2)
                .padding(.horizontal, 4)
                .frame(width: max(columnWidth - 2, 1), height: max(placed.height, 1),
                       alignment: .topLeading)
                .background(colour(for: placed.item))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .offset(x: 26 + Double(placed.column) * columnWidth, y: placed.top)
        }
        .accessibilityIdentifier("day.item.\(CalendarWords.sourceKey(placed.item.source))")
        .accessibilityLabel(Text(spoken(placed.item)))
    }



    private func colour(for item: CalendarItem) -> Color {
        switch item.look {



        case .event: .blue.opacity(0.75)
        case .task: .accentColor.opacity(0.25)
        case .routine: .orange.opacity(0.35)
        }
    }

    private func spoken(_ item: CalendarItem) -> String {
        var parts = [CalendarWords.time(item.start, timeZoneId: timeZoneId),
                     "bis", CalendarWords.time(item.end, timeZoneId: timeZoneId),
                     item.title]
        if item.hasBox { parts.append("zum Abhaken") }
        if item.isPinned { parts.append("feste Zeit") }
        if item.isEstimate { parts.append("ungefähre Dauer") }
        return parts.joined(separator: " ")
    }










    private func move(_ steps: Int) {
        guard steps != 0 else { return }
        shown = CalendarNavigation.step(steps, of: .day, from: shown ?? dayStart,
                                        timeZoneId: timeZoneId)
    }



    private var snapshot: Snapshot { library.snapshot() }
    private var timeZoneId: String { snapshot.timeZoneId }
    private var filter: AreaFilter { areaFilter ?? AreaFilter(defaults: defaults) }

    private var day: CalendarDay {
        CalendarViews.day(snapshot, on: shown ?? dayStart, filter: filter)
    }

    private var week: CalendarWeek {
        CalendarViews.week(snapshot, containing: shown ?? dayStart, filter: filter)
    }
}
