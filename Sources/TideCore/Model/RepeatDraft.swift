import Foundation











public enum RepeatDraft {


    public enum Choice: String, CaseIterable, Hashable, Sendable {
        case none, fixed, sinceDone, countPerPeriod
    }


    public static func word(for choice: Choice) -> String {
        switch choice {
        case .none: return noRepeatWord
        case .fixed: return "Fester Termin"
        case .sinceDone: return "Abstand nach Erledigung"
        case .countPerPeriod: return "Anzahl pro Zeitraum"
        }
    }


    public static func choice(of rule: RepeatRule?) -> Choice {
        guard let rule else { return .none }
        switch rule.type {
        case .fixed: return .fixed
        case .sinceDone: return .sinceDone
        case .countPerPeriod: return .countPerPeriod
        }
    }




    public static let weekdayRange = 1...7
    public static let minuteOfDayRange = 0...1439
    public static let intervalDaysRange = 1...365
    public static let countRange = 1...30
    public static let periodDaysRange = 1...365
    public static let leadDaysRange = 0...60










    public static func stepperRange(_ range: ClosedRange<Int>, holding value: Int) -> ClosedRange<Int> {
        min(range.lowerBound, value)...max(range.upperBound, value)
    }






    public static func empty(_ choice: Choice, id: UUID = UUID(), now: Date,
                             by writer: Writer) -> RepeatRule? {
        let type: RepeatType
        switch choice {
        case .none: return nil
        case .fixed: type = .fixed(isoWeekday: 1, minuteOfDay: 9 * 60)
        case .sinceDone: type = .sinceDone(intervalDays: 14)
        case .countPerPeriod: type = .countPerPeriod(count: 4, periodDays: 7)
        }
        let meta = RecordMeta(id: id, createdAt: now, updatedAt: now, updatedBy: writer,
                              version: 0, deleted: false)
        return RepeatRule(meta: meta, type: type, leadDays: 0)
    }




















    public static func prepared(_ rule: RepeatRule) -> RepeatRule {
        var fixed = rule
        fixed.leadDays = max(rule.leadDays, leadDaysRange.lowerBound)
        switch rule.type {
        case let .fixed(weekday, minute):
            fixed.type = .fixed(isoWeekday: clamp(weekday, weekdayRange),
                                minuteOfDay: clamp(minute, minuteOfDayRange))
        case let .sinceDone(days):
            fixed.type = .sinceDone(intervalDays: max(days, intervalDaysRange.lowerBound))
        case let .countPerPeriod(count, periodDays):
            fixed.type = .countPerPeriod(count: max(count, countRange.lowerBound),
                                         periodDays: max(periodDays, periodDaysRange.lowerBound))
        }
        return fixed
    }





    public static func problems(_ rule: RepeatRule) -> [String] {
        [RepeatRule.problem(rule.type, leadDays: rule.leadDays)].compactMap { $0 }
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }




    public static let noRepeatWord = "Keine"








    public static let unknownRepeatWord = "Unbekannt"


    public static func word(for ruleId: UUID?, in rules: [RepeatRule]) -> String {
        guard let rule = live(ruleId, in: rules) else {
            return ruleId == nil ? noRepeatWord : unknownRepeatWord
        }
        return word(for: rule)
    }


    public static func spokenWord(for ruleId: UUID?, in rules: [RepeatRule]) -> String {
        guard let rule = live(ruleId, in: rules) else {
            return ruleId == nil ? noRepeatWord : unknownRepeatWord
        }
        return spokenWord(for: rule)
    }








    public static func footer(for ruleId: UUID?, in rules: [RepeatRule]) -> String {
        guard let rule = live(ruleId, in: rules) else {
            if ruleId == nil { return "Ohne Wiederholung kommt die Aufgabe genau einmal." }
            return "Diese Wiederholung gibt es nicht mehr. Tippe auf die Zeile und wähle eine neue."
        }
        if let lead = leadWord(rule.leadDays) {





            return "\(lead). Geplant wird damit noch nichts."
        }
        return "Vorlauf: so viele Tage vorher taucht die Aufgabe auf (0 = am Tag selbst)."
    }

    private static func live(_ ruleId: UUID?, in rules: [RepeatRule]) -> RepeatRule? {
        guard let ruleId else { return nil }
        guard let rule = rules.first(where: { $0.meta.id == ruleId }), !rule.meta.deleted else {
            return nil
        }
        return rule
    }


    public static func word(for rule: RepeatRule) -> String {
        switch prepared(rule).type {
        case let .fixed(weekday, minute):
            return "Jeden \(weekdayWord(weekday)), \(clockWord(minute))"
        case let .sinceDone(days):
            return days == 1 ? "Jeden Tag nach Erledigung" : "Alle \(days) Tage nach Erledigung"
        case let .countPerPeriod(count, periodDays):
            return periodDays == 1 ? "\(count) × pro Tag" : "\(count) × in \(periodDays) Tagen"
        }
    }





    public static func spokenWord(for rule: RepeatRule) -> String {
        switch prepared(rule).type {
        case let .fixed(weekday, minute):
            return "Jeden \(weekdayWord(weekday)) um \(spokenClockWord(minute))"
        case .sinceDone:
            return word(for: rule)          
        case let .countPerPeriod(count, periodDays):
            return periodDays == 1 ? "\(count) mal pro Tag" : "\(count) mal in \(periodDays) Tagen"
        }
    }





    public static func leadWord(_ leadDays: Int) -> String? {


        let days = max(leadDays, leadDaysRange.lowerBound)
        guard days > 0 else { return nil }
        return days == 1 ? "Erscheint 1 Tag vorher" : "Erscheint \(days) Tage vorher"
    }











    public static func dayCountWord(_ days: Int) -> String {
        days == 1 ? "1 Tag" : "\(days) Tage"
    }




    public static func countWord(_ count: Int) -> String {
        "\(count) mal"
    }



    public static func weekdayWord(_ isoWeekday: Int) -> String {
        let names = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
        let index = clamp(isoWeekday, weekdayRange) - 1
        return names[index]
    }


    public static func clockWord(_ minuteOfDay: Int) -> String {
        let minute = clamp(minuteOfDay, minuteOfDayRange)
        return String(format: "%d:%02d", minute / 60, minute % 60)
    }


    public static func spokenClockWord(_ minuteOfDay: Int) -> String {
        let minute = clamp(minuteOfDay, minuteOfDayRange)
        let rest = minute % 60
        return rest == 0 ? "\(minute / 60) Uhr" : "\(minute / 60) Uhr \(rest)"
    }




    public static func minuteOfDay(of date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return clamp((parts.hour ?? 0) * 60 + (parts.minute ?? 0), minuteOfDayRange)
    }














    public static func date(forMinuteOfDay minuteOfDay: Int, on day: Date,
                           calendar: Calendar) -> Date {
        let minute = clamp(minuteOfDay, minuteOfDayRange)
        let start = calendar.startOfDay(for: day)
        return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0,
                             of: start) ?? start
    }
















    public static func pickerDate(forMinuteOfDay minuteOfDay: Int, near day: Date,
                                  calendar: Calendar) -> Date {
        let minute = clamp(minuteOfDay, minuteOfDayRange)
        let first = calendar.startOfDay(for: day)
        for step in 0...2 {
            guard let anchor = calendar.date(byAdding: .day, value: step, to: first) else { continue }


            guard let after = calendar.date(byAdding: .day, value: 1,
                                            to: calendar.startOfDay(for: anchor)),
                  after.timeIntervalSince(calendar.startOfDay(for: anchor)) >= 24 * 60 * 60 else {
                continue
            }
            let candidate = date(forMinuteOfDay: minute, on: anchor, calendar: calendar)
            if RepeatDraft.minuteOfDay(of: candidate, calendar: calendar) == minute {
                return candidate
            }
        }
        return date(forMinuteOfDay: minute, on: day, calendar: calendar)
    }
}
