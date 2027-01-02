import Foundation





public struct YearDay: Hashable, Sendable {

    public var dayStart: Date

    public var dayOfMonth: Int

    public var isToday: Bool

    public init(dayStart: Date, dayOfMonth: Int, isToday: Bool) {
        self.dayStart = dayStart
        self.dayOfMonth = dayOfMonth
        self.isToday = isToday
    }
}







public struct YearMonth: Hashable, Sendable {

    public var monthStart: Date


    public var weeks: Array<[YearDay?]>

    public init(monthStart: Date, weeks: Array<[YearDay?]>) {
        self.monthStart = monthStart
        self.weeks = weeks
    }
}


public struct YearGrid: Hashable, Sendable {

    public var yearStart: Date

    public var months: [YearMonth]

    public init(yearStart: Date, months: [YearMonth]) {
        self.yearStart = yearStart
        self.months = months
    }
}





public enum YearViews {

    public static func year(containing date: Date, timeZoneId: String, now: Date) -> YearGrid {
        let timeZone = TimeZone(identifier: timeZoneId) ?? TimeZone(secondsFromGMT: 0)!
        let calendar = TideCalendar.make(timeZone: timeZone)
        let yearStart = calendar.dateInterval(of: .year, for: date)?.start ?? calendar.startOfDay(for: date)
        let todayStart = calendar.startOfDay(for: now)

        let months: [YearMonth] = (0..<12).compactMap { monthOffset in
            guard let monthStart = calendar.date(byAdding: .month, value: monthOffset, to: yearStart) else {
                return nil
            }
            return month(startingAt: monthStart, todayStart: todayStart, calendar: calendar)
        }
        return YearGrid(yearStart: yearStart, months: months)
    }

    private static func month(startingAt monthStart: Date, todayStart: Date, calendar: Calendar) -> YearMonth {
        let start = calendar.startOfDay(for: monthStart)
        guard let nextMonth = calendar.date(byAdding: .month, value: 1, to: start) else {
            return YearMonth(monthStart: start, weeks: [])
        }
        let monthEnd = calendar.startOfDay(for: nextMonth)










        var weeks: Array<[YearDay?]> = []
        var row: [YearDay?] = []
        var lastColumn = -1
        var cursor = start
        while cursor < monthEnd {
            let dayStart = calendar.startOfDay(for: cursor)
            let column = (calendar.component(.weekday, from: dayStart) - calendar.firstWeekday + 7) % 7
            if column <= lastColumn {
                row.append(contentsOf: Array(repeating: nil, count: 7 - row.count))
                weeks.append(row)
                row = []
            }

            row.append(contentsOf: Array(repeating: nil, count: column - row.count))
            row.append(YearDay(dayStart: dayStart, dayOfMonth: calendar.component(.day, from: dayStart),
                               isToday: dayStart == todayStart))
            lastColumn = column
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart) else { break }
            let nextDayStart = calendar.startOfDay(for: nextDay)
            guard nextDayStart > dayStart else { break }
            cursor = nextDayStart
        }
        if !row.isEmpty {
            row.append(contentsOf: Array(repeating: nil, count: 7 - row.count))
            weeks.append(row)
        }
        return YearMonth(monthStart: start, weeks: weeks)
    }
}
