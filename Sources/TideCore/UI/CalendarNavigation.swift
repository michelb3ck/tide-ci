import Foundation


public enum CalendarPeriod: String, Hashable, Sendable, CaseIterable { case month, week, day }



public enum CalendarNavigation {


    public static func start(of period: CalendarPeriod, containing date: Date, timeZoneId: String) -> Date {
        let cal = calendar(for: timeZoneId)
        switch period {
        case .month:
            return cal.dateInterval(of: .month, for: date)?.start ?? cal.startOfDay(for: date)
        case .week:
            return cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
        case .day:
            return cal.startOfDay(for: date)
        }
    }


    public static func step(_ steps: Int, of period: CalendarPeriod, from date: Date, timeZoneId: String) -> Date {
        let anchor = start(of: period, containing: date, timeZoneId: timeZoneId)
        guard steps != 0 else { return anchor }
        let cal = calendar(for: timeZoneId)
        let moved: Date?
        switch period {
        case .month:
            moved = cal.date(byAdding: .month, value: steps, to: anchor)
        case .week:
            moved = cal.date(byAdding: .weekOfYear, value: steps, to: anchor)
        case .day:
            moved = cal.date(byAdding: .day, value: steps, to: anchor)
        }
        guard let moved else { return anchor }
        return start(of: period, containing: moved, timeZoneId: timeZoneId)
    }
















    public static func carry(_ day: Date, by steps: Int, of period: CalendarPeriod,
                             timeZoneId: String) -> Date {
        let dayStart = start(of: .day, containing: day, timeZoneId: timeZoneId)
        guard steps != 0 else { return dayStart }
        let cal = calendar(for: timeZoneId)
        let moved: Date?
        switch period {
        case .month:
            moved = cal.date(byAdding: .month, value: steps, to: dayStart)
        case .week:
            moved = cal.date(byAdding: .weekOfYear, value: steps, to: dayStart)
        case .day:
            moved = cal.date(byAdding: .day, value: steps, to: dayStart)
        }
        guard let moved else { return dayStart }
        return start(of: .day, containing: moved, timeZoneId: timeZoneId)
    }


    public static func contains(_ day: Date, in period: CalendarPeriod, around anchor: Date, timeZoneId: String) -> Bool {
        start(of: period, containing: day, timeZoneId: timeZoneId)
            == start(of: period, containing: anchor, timeZoneId: timeZoneId)
    }

    private static func calendar(for timeZoneId: String) -> Calendar {
        TideCalendar.make(timeZone: TimeZone(identifier: timeZoneId) ?? TimeZone(secondsFromGMT: 0)!)
    }
}
