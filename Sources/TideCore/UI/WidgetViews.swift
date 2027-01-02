import Foundation


public struct NextItem: Hashable, Sendable {
    public var item: CalendarItem

    public var dayStart: Date

    public var hasStarted: Bool

    public init(item: CalendarItem, dayStart: Date, hasStarted: Bool) {
        self.item = item
        self.dayStart = dayStart
        self.hasStarted = hasStarted
    }
}


public struct TodayOverview: Hashable, Sendable {
    public var dayStart: Date
    public var timeZoneId: String

    public var remaining: [CalendarItem]


    public var allDay: [CalendarItem]
    public var deadlines: [DayDeadline]
    public var load: DayLoad
    public var marks: DayMarks
    public var weather: WeatherDay?

    public var next: NextItem?

    public init(dayStart: Date, timeZoneId: String, remaining: [CalendarItem],
                allDay: [CalendarItem], deadlines: [DayDeadline], load: DayLoad,
                marks: DayMarks, weather: WeatherDay?, next: NextItem?) {
        self.dayStart = dayStart
        self.timeZoneId = timeZoneId
        self.remaining = remaining
        self.allDay = allDay
        self.deadlines = deadlines
        self.load = load
        self.marks = marks
        self.weather = weather
        self.next = next
    }
}






public enum WidgetViews {











    public static func today(_ snapshot: Snapshot, now: Date, filter: AreaFilter?,
                             weather: WeatherForecast? = nil) -> TodayOverview {
        let day = CalendarViews.day(snapshot, on: now, filter: filter, weather: weather)
        let remaining = day.timed.filter { $0.end > now }
        return TodayOverview(
            dayStart: day.dayStart,
            timeZoneId: day.timeZoneId,
            remaining: remaining,
            allDay: day.allDay,
            deadlines: day.deadlines,
            load: day.load,
            marks: day.marks,
            weather: day.weather,
            next: next(snapshot, now: now, filter: filter, daysAhead: 0, weather: weather)
        )
    }










    public static func next(_ snapshot: Snapshot, now: Date, filter: AreaFilter?,
                            daysAhead: Int, weather: WeatherForecast? = nil) -> NextItem? {
        let calendar = TideCalendar.make(timeZone: snapshot.timeZone ?? TimeZone(secondsFromGMT: 0)!)
        let todayStart = calendar.startOfDay(for: now)
        for offset in 0...max(0, daysAhead) {
            guard let date = calendar.date(byAdding: .day, value: offset, to: todayStart) else { break }
            let day = CalendarViews.day(snapshot, on: date, filter: filter, weather: weather)
            if let item = day.timed.first(where: { $0.end > now }) {
                return NextItem(item: item, dayStart: day.dayStart, hasStarted: item.start <= now)
            }
        }
        return nil
    }
}
