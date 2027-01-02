import Foundation
import TideCore








enum CalendarWords {





    static func free(_ minutes: Int) -> String {
        guard minutes > 0 else { return "nichts mehr frei" }
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "noch \(m) Min frei" }
        if m == 0 { return "noch \(h) h frei" }
        return "noch \(h) h \(m) frei"
    }









    static func loadSentence(_ load: DayLoad) -> String {
        guard load.availableMinutes > 0 else { return "nichts verplant, der Tag ist nicht verfügbar" }
        return "\(spokenSpan(load.plannedMinutes)) von \(spokenSpan(load.availableMinutes)) "
            + "verplant, noch \(spokenSpan(load.freeMinutes)) frei"
    }


    private static func hours(_ minutes: Int) -> String {
        let halves = Int((Double(minutes) / 30.0).rounded())
        let whole = halves / 2
        return halves % 2 == 0 ? "\(whole)" : "\(whole),5"
    }









    private static func spokenSpan(_ minutes: Int) -> String {
        if minutes <= 0 { return "0 Stunden" }
        if minutes < 60 { return "\(minutes) Minuten" }
        let value = hours(minutes)
        return value == "1" ? "1 Stunde" : "\(value) Stunden"
    }





    static func marks(_ marks: DayMarks) -> String {
        var parts: [String] = []
        if marks.deadlineCount == 1 { parts.append("1 Frist") }
        if marks.deadlineCount > 1 { parts.append("\(marks.deadlineCount) Fristen") }
        if marks.hasHardDeadline { parts.append("davon eine harte") }
        if marks.hasBirthday { parts.append("Geburtstag") }
        return parts.joined(separator: ", ")
    }






    static func deadline(_ deadline: DayDeadline, timeZoneId: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.timeZone = TimeZone(identifier: timeZoneId) ?? .current
        f.dateFormat = "HH:mm"
        let hard = deadline.isHard ? " (hart)" : ""
        return "Frist: \(deadline.title), \(f.string(from: deadline.at))\(hard)"
    }


    static func monthTitle(_ monthStart: Date, timeZoneId: String) -> String {
        formatted(monthStart, timeZoneId: timeZoneId, format: "LLLL yyyy")
    }


    static func dayTitle(_ dayStart: Date, timeZoneId: String) -> String {
        formatted(dayStart, timeZoneId: timeZoneId, format: "EEEE, d. MMMM yyyy")
    }


    static func weekdayShort(_ dayStart: Date, timeZoneId: String) -> String {
        formatted(dayStart, timeZoneId: timeZoneId, format: "EE")
    }


    static func weekdayAndDay(_ dayStart: Date, timeZoneId: String) -> String {
        formatted(dayStart, timeZoneId: timeZoneId, format: "EE, d.")
    }


    static func weekRange(_ days: [CalendarDay], timeZoneId: String) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        return weekRange(from: first.dayStart, to: last.dayStart, timeZoneId: timeZoneId)
    }







    static func weekRange(from first: Date, to last: Date, timeZoneId: String) -> String {


        let sameMonth = formatted(first, timeZoneId: timeZoneId, format: "yyyy-MM")
            == formatted(last, timeZoneId: timeZoneId, format: "yyyy-MM")
        let from = formatted(first, timeZoneId: timeZoneId, format: sameMonth ? "d." : "d. MMMM")
        let to = formatted(last, timeZoneId: timeZoneId, format: "d. MMMM yyyy")
        return "\(from) – \(to)"
    }


    static func dayNumber(_ dayStart: Date, timeZoneId: String) -> String {
        formatted(dayStart, timeZoneId: timeZoneId, format: "d")
    }







    static func sourceKey(_ source: CalendarItem.Source) -> String {
        switch source {
        case .slot(let id): "slot.\(id.uuidString.lowercased())"
        case .event(let id): "event.\(id)"
        }
    }


    static func time(_ date: Date, timeZoneId: String) -> String {
        formatted(date, timeZoneId: timeZoneId, format: "HH:mm")
    }




    private static func formatted(_ date: Date, timeZoneId: String, format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.timeZone = TimeZone(identifier: timeZoneId) ?? .current
        f.dateFormat = format
        return f.string(from: date)
    }
}
