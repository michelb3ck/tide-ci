import Foundation


public protocol TideClock: Sendable {
    var now: Date { get }
}

public struct SystemClock: TideClock {
    public init() {}

    public var now: Date { TideDate.normalize(Date()) }
}


public struct SimulatedClock: TideClock {
    public private(set) var now: Date
    public init(start: Date) { now = start }
    public mutating func advance(seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }

    public mutating func advance(days: Int, in timeZone: TimeZone) {
        let cal = TideCalendar.make(timeZone: timeZone)
        now = cal.date(byAdding: .day, value: days, to: now) ?? now.addingTimeInterval(Double(days) * 86_400)
    }
    public mutating func set(_ date: Date) { now = date }
}

public enum TideCalendar {

    public static func make(timeZone: TimeZone) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        return cal
    }
}
