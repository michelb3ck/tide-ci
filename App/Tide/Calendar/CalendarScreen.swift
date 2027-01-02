import SwiftUI
import TideCore



enum CalendarRoute: Hashable {

    case day(Date)
}





enum CalendarMode: String, CaseIterable, Hashable {
    case month = "Monat"
    case week = "Woche"
}
















struct CalendarScreen: View {
    let defaults: ShellDefaults

    @Environment(Library.self) private var library
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var path: [CalendarRoute] = []
    @State private var mode: CalendarMode = .month

    @State private var anchor: Date = Date()

    @State private var chosen: Date?
    @State private var filterIsOpen = false








    @State private var areaFilter: AreaFilter?

    #if os(iOS)



    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isLandscapePhone: Bool { verticalSizeClass == .compact }
    #else
    private var isLandscapePhone: Bool { false }
    #endif

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if isLandscapePhone {
                    LandscapeWeek(week: week, timeZoneId: snapshot.timeZoneId, onDay: open(_:))

















                        .contentShape(Rectangle())
                        .simultaneousGesture(periodSwipe)






                        .accessibilityAction(named: Text("Woche zur\u{00FC}ck")) { move(-1) }
                        .accessibilityAction(named: Text("Woche vor")) { move(1) }
                } else if mode == .week {
                    WeekList(week: week, timeZoneId: snapshot.timeZoneId, onDay: open(_:),
                             onPrev: { move(-1) }, onNext: { move(1) })





                        .simultaneousGesture(periodSwipe)
                } else {
                    monthAndDayList
                }
            }








            .navigationTitle(isLandscapePhone
                             ? CalendarWords.monthTitle(month.monthStart,
                                                        timeZoneId: snapshot.timeZoneId)
                             : "")
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif


            .onAppear {
                areaFilter = AreaFilter(defaults: defaults)








                if chosen == nil {
                    chosen = CalendarViews.day(snapshot, on: anchor, filter: filter).dayStart
                }
            }















            .onChange(of: period) { _, _ in
                anchor = CalendarNavigation.start(of: period, containing: chosen ?? anchor,
                                                  timeZoneId: snapshot.timeZoneId)
            }
            .toolbar { toolbar }





            .sheet(isPresented: $filterIsOpen, onDismiss: {
                areaFilter = AreaFilter(defaults: defaults)
            }) {
                AreaFilterSheet(prefix: "calendar.filter", areas: library.areas,
                                defaults: defaults) {
                    filterIsOpen = false
                    areaFilter = AreaFilter(defaults: defaults)
                }
            }
            .navigationDestination(for: CalendarRoute.self) { route in
                switch route {
                case .day(let dayStart):
                    DayScreen(dayStart: dayStart, defaults: defaults, path: $path)
                }
            }
        }
    }



    @ViewBuilder
    private var monthAndDayList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {




                HStack(spacing: 8) {
                    Text(CalendarWords.monthTitle(month.monthStart,
                                                  timeZoneId: snapshot.timeZoneId))
                        .font(.title2).bold()
                        .accessibilityIdentifier("calendar.title")
                    Spacer(minLength: 0)
                    monthArrows
                }
                .accessibilityElement(children: .contain)
                monthGrid









                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                CalendarDayList(day: chosenDay, timeZoneId: snapshot.timeZoneId,
                                onOpen: { open(chosenDay.dayStart) })
            }
            .padding(.horizontal)
        }
    }








    private var monthArrows: some View {
        HStack(spacing: 4) {
            Button { move(-1) } label: { Label("Monat zur\u{00FC}ck", systemImage: "chevron.left") }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("calendar.prev")
            Button { move(1) } label: { Label("Monat vor", systemImage: "chevron.right") }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("calendar.next")
        }
    }




    private var monthGrid: some View {
        VStack(spacing: 4) {
            HStack {
                ForEach(month.weeks.first ?? [], id: \.dayStart) { day in
                    Text(CalendarWords.weekdayShort(day.dayStart, timeZoneId: snapshot.timeZoneId))
                        .font(.caption2)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)      
                }
            }
            ForEach(Array(month.weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 4) {
                    ForEach(week, id: \.dayStart) { day in
                        cell(for: day)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar.month")


        .simultaneousGesture(periodSwipe)
    }














    private var periodSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > 60, abs(dx) > 1.5 * abs(dy) else { return }
                move(dx < 0 ? 1 : -1)
            }
    }







    private func cell(for day: CalendarDay) -> some View {
        let key = Self.key(day.dayStart, timeZoneId: snapshot.timeZoneId)
        let isChosen = day.dayStart == chosenDay.dayStart







        return VStack(spacing: 2) {
            Button {
                tap(day)
            } label: {
                Text(CalendarWords.dayNumber(day.dayStart, timeZoneId: snapshot.timeZoneId))
                    .font(.callout)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("calendar.day.\(key)")
            .accessibilityLabel(Text(dayCellLabel(day)))
            .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)





            LoadBar(fraction: day.load.fraction)
                .frame(height: 4)
                .accessibilityElement()
                .accessibilityIdentifier("calendar.day.\(key).load")
                .accessibilityLabel(Text(CalendarWords.loadSentence(day.load)))
            Text(CalendarWords.marks(day.marks))
                .font(.caption2)
                .foregroundStyle(day.marks.hasHardDeadline ? .red : .secondary)
                .opacity(day.marks.deadlineCount > 0 ? 1 : 0)
                .accessibilityIdentifier("calendar.day.\(key).marks")
                .accessibilityHidden(day.marks.deadlineCount == 0)
        }











        .accessibilityElement(children: .contain)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(isChosen ? Color.accentColor.opacity(0.18) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }



    private func dayCellLabel(_ day: CalendarDay) -> String {
        let number = CalendarWords.dayNumber(day.dayStart, timeZoneId: snapshot.timeZoneId)
        let marks = CalendarWords.marks(day.marks)
        return marks.isEmpty ? number : "\(number), \(marks)"
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {







            modePicker
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Heute") { today() }
                .accessibilityIdentifier("calendar.today")
        }
        ToolbarItem(placement: .primaryAction) {








            Button { filterIsOpen = true } label: {
                Label(filterSpoken, systemImage: filterIcon)
            }
            .labelStyle(.iconOnly)
            .accessibilityIdentifier("calendar.filter")
        }
    }



    @ViewBuilder
    private var modePicker: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Picker("Ansicht", selection: $mode) {
                ForEach(CalendarMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("calendar.mode")
        } else {
            Picker("Ansicht", selection: $mode) {
                ForEach(CalendarMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)




            .fixedSize()
            .accessibilityIdentifier("calendar.mode")
        }
    }




    private var filterIcon: String {
        shownAreaCount < library.areas.count
            ? "line.3.horizontal.decrease.circle.fill"
            : "line.3.horizontal.decrease.circle"
    }



    private var filterSpoken: String {
        "Bereiche, \(shownAreaCount) von \(library.areas.count) sichtbar"
    }

    private var shownAreaCount: Int {
        library.areas.filter { filter.isVisible($0) }.count
    }



    private var snapshot: Snapshot { library.snapshot() }

    private var filter: AreaFilter { areaFilter ?? AreaFilter(defaults: defaults) }

    private var month: CalendarMonth {
        CalendarViews.month(snapshot, containing: anchor, filter: filter)
    }

    private var week: CalendarWeek {




        CalendarViews.week(snapshot, containing: chosen ?? anchor, filter: filter)
    }



    private var chosenDay: CalendarDay {
        CalendarViews.day(snapshot, on: chosen ?? anchor, filter: filter)
    }















    private func tap(_ day: CalendarDay) {
        if day.dayStart == chosenDay.dayStart {
            open(day.dayStart)
        } else {
            chosen = day.dayStart
        }
    }

    private func open(_ dayStart: Date) {
        path.append(.day(dayStart))
    }





    private var period: CalendarPeriod {
        (isLandscapePhone || mode == .week) ? .week : .month
    }














    private func move(_ steps: Int) {
        guard steps != 0 else { return }
        let zone = snapshot.timeZoneId











        let from = CalendarNavigation.contains(chosen ?? anchor, in: period, around: anchor,
                                               timeZoneId: zone) ? (chosen ?? anchor) : anchor
        anchor = CalendarNavigation.step(steps, of: period, from: anchor, timeZoneId: zone)
        chosen = CalendarNavigation.carry(from, by: steps, of: period, timeZoneId: zone)
    }





    private func today() {
        let now = Date()
        anchor = CalendarNavigation.start(of: period, containing: now,
                                          timeZoneId: snapshot.timeZoneId)
        chosen = CalendarViews.day(snapshot, on: now, filter: filter).dayStart
    }


    static func key(_ date: Date, timeZoneId: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: timeZoneId) ?? .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}



struct LoadBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(colour).frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
    }




    private var colour: Color {
        if fraction >= 1 { return .red }
        if fraction >= 0.75 { return .orange }
        return .accentColor
    }
}
