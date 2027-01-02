import Foundation


public enum SentenceClass: String, Codable, CaseIterable, Hashable, Sendable {
    case event      
    case task       
    case pinnedTask 
    case note       
}


public struct SentenceReading: Hashable, Sendable {
    public var sentenceClass: SentenceClass


    public var title: String


    public var start: Date?


    public var hasClockTime: Bool

    public var deadline: Date?

    public var alternative: SentenceClass?

    public var signals: [String]

    public init(sentenceClass: SentenceClass, title: String, start: Date?, hasClockTime: Bool,
                deadline: Date?, alternative: SentenceClass?, signals: [String]) {
        self.sentenceClass = sentenceClass
        self.title = title
        self.start = start
        self.hasClockTime = hasClockTime
        self.deadline = deadline
        self.alternative = alternative
        self.signals = signals
    }
}





public enum SentenceRules {


    public static func read(_ text: String, now: Date, timeZone: TimeZone) -> SentenceReading {











        let cleaned = SentenceRules.withoutZeroWidth(text).precomposedStringWithCanonicalMapping
        let rawTokens = SentenceRules.wordsOf(cleaned)
        guard !rawTokens.isEmpty else {
            return SentenceReading(sentenceClass: .note, title: "", start: nil,
                                   hasClockTime: false, deadline: nil, alternative: nil, signals: [])
        }









        let matchTokens = rawTokens.map { MatchToken($0) }

        let calendar = TideCalendar.make(timeZone: timeZone)
        let todayComps = calendar.dateComponents([.year, .month, .day, .weekday], from: now)
        let today = CalendarDay(year: todayComps.year ?? 1970,
                                month: todayComps.month ?? 1,
                                day: todayComps.day ?? 1)

        let todayIsoWeekday = ((todayComps.weekday ?? 2) + 5) % 7

        let span = findLongestTimeSpan(in: matchTokens, today: today,
                                       todayIsoWeekday: todayIsoWeekday, calendar: calendar)




        let dayHalf: DayHalf?
        if let consumed = span?.dayPartToken {
            dayHalf = halfOfWord(consumed)
        } else {
            dayHalf = halfOfDay(in: matchTokens)
        }



        let start: Date?
        let deadline: Date?
        let hasClockTime: Bool
        if let span {
            let resolvedDay = span.day ?? today
            if span.isDeadline {


                let clock = span.clock ?? ClockTime(hour: 23, minute: 59)
                start = nil
                hasClockTime = false
                deadline = buildDate(day: resolvedDay,
                                     clock: resolveHalfOfDay(clock, day: resolvedDay, today: today,
                                                             now: now, part: dayHalf,
                                                             calendar: calendar),
                                     calendar: calendar)
            } else if let clock = span.clock {
                start = buildDate(day: resolvedDay,
                                  clock: resolveHalfOfDay(clock, day: resolvedDay, today: today,
                                                          now: now, part: dayHalf,
                                                          calendar: calendar),
                                  calendar: calendar)
                hasClockTime = true
                deadline = nil
            } else {
                start = buildDate(day: resolvedDay, clock: ClockTime(hour: 0, minute: 0),
                                  calendar: calendar)
                hasClockTime = false
                deadline = nil
            }
        } else {
            start = nil
            hasClockTime = false
            deadline = nil
        }

        let title = buildTitle(rawTokens: rawTokens, removedRange: span?.range)


        let (eventSignals, taskSignals) = extractSignals(from: matchTokens)
        let hasEvent = !eventSignals.isEmpty
        let hasVerb = !taskSignals.isEmpty
        let hasAnyTime = start != nil || deadline != nil

        let sentenceClass: SentenceClass
        let alternative: SentenceClass?
        let signals: [String]

        switch (hasEvent, hasVerb) {
        case (true, false):
            sentenceClass = .event
            alternative = nil
            signals = eventSignals
        case (false, true):
            sentenceClass = hasClockTime ? .pinnedTask : .task
            alternative = nil
            signals = taskSignals
        case (true, true):


            sentenceClass = hasClockTime ? .pinnedTask : .task
            alternative = .event
            signals = eventSignals + taskSignals
        case (false, false):
            if hasAnyTime {

                sentenceClass = hasClockTime ? .pinnedTask : .task
                alternative = .note
            } else {
                sentenceClass = .note
                alternative = nil
            }
            signals = []
        }

        return SentenceReading(sentenceClass: sentenceClass, title: title, start: start,
                               hasClockTime: hasClockTime, deadline: deadline,
                               alternative: alternative, signals: signals)
    }




    private static let weekdays: [String: Int] = [
        "montag": 0,
        "dienstag": 1,
        "mittwoch": 2,
        "donnerstag": 3,
        "freitag": 4,
        "samstag": 5,
        "sonntag": 6,
    ]

    private static let nextWeekModifiers: Set<String> = [
        "nächsten", "nächste", "nächstes",
    ]











    private static let dayParts: Set<String> = [
        "früh", "morgens", "vormittags", "mittags", "nachmittags", "abends",
        "morgen", "abend", "vormittag", "mittag", "nachmittag", "nacht", "nachts",
    ]






    private static let dayPartAdverbs: Set<String> = [
        "früh", "morgens", "vormittags", "mittags", "nachmittags", "abends", "nachts",
    ]


    private enum DayHalf {
        case am     
        case noon   
        case pm     
        case night  
    }

    private static let amParts: Set<String> = ["früh", "morgens", "vormittags", "vormittag",
                                               "morgen"]
    private static let pmParts: Set<String> = ["nachmittags", "nachmittag", "abends", "abend"]
    private static let nightParts: Set<String> = ["nachts", "nacht"]



    private static let noonParts: Set<String> = ["mittags", "mittag"]


    private static let gregorianFromYear = 1583


    private static func halfOfWord(_ token: String) -> DayHalf? {
        if amParts.contains(token) { return .am }
        if pmParts.contains(token) { return .pm }
        if nightParts.contains(token) { return .night }
        if noonParts.contains(token) { return .noon }
        return nil
    }











    private static func halfOfDay(in tokens: [MatchToken]) -> DayHalf? {
        for token in tokens {
            let word = token.forList
            if dayPartAdverbs.contains(word) { return halfOfWord(word) }
        }
        return nil
    }

    private static let eventWords: Set<String> = [
        "termin", "kino", "vorlesung", "seminar", "klausur", "meeting", "besprechung", "konzert",
        "theater", "hochzeit", "geburtstagsfeier", "einladung", "vorstellungsgespräch",



        "vorstellungsgespraech", "zahnarzt",
        "arzt", "augenarzt", "friseur", "physio", "elternabend", "weihnachtsfeier",
    ]



    private static let personWords: Set<String> = [
        "lisa", "papa", "mama", "oma", "opa", "jonas", "finn", "lena", "tim", "sarah", "anna",
        "max", "paul", "marie", "herr", "frau",
    ]

    private static let taskVerbs: Set<String> = [
        "kaufen", "einkaufen", "anrufen", "erledigen", "lernen", "schreiben", "abgeben", "buchen",
        "bezahlen", "putzen", "waschen", "aufräumen", "mailen", "fragen", "abholen", "reparieren",
        "üben", "lesen", "kündigen", "bestellen", "drucken", "packen", "vorbereiten", "rausbringen",
        "gießen", "tanken", "wechseln", "zurückgeben", "ausleihen", "verschicken", "melden",
        "prüfen", "planen", "durchlesen", "korrigieren", "sortieren", "holen", "vereinbaren",
        "bestätigen", "telefonieren", "absagen", "kochen", "spülen",
    ]



    private static func normalizeForMatching(_ token: String) -> String {
        var lower = token.lowercased()

        if lower.unicodeScalars.last == "," {
            lower.unicodeScalars.removeLast()
        }
        return lower
    }























    private struct MatchToken {



        let forms: [String]



        private let lowercasedWhole: String

        init(_ token: String) {
            lowercasedWhole = token.lowercased()
            var out = [normalizeForMatching(token)]
            while let last = out[out.count - 1].unicodeScalars.last, titleEndMarks.contains(last) {
                var scalars = Array(out[out.count - 1].unicodeScalars)
                scalars.removeLast()
                out.append(String(String.UnicodeScalarView(scalars)))
            }
            forms = out
        }




        var forList: String { forms[forms.count - 1] }


































        func carriesMark<S: StringProtocol>(after form: S) -> Bool {
            String(form) != lowercasedWhole
        }



        func reads(_ word: String) -> Bool { forms.contains(word) }




        func leadsOn(_ word: String) -> Bool { reads(word) && !carriesMark(after: word) }



        func firstForm(in words: Set<String>) -> String? {
            for form in forms where words.contains(form) { return form }
            return nil
        }
    }









    private static func firstInt(of token: MatchToken, maxLength: Int = 2,
                                 exactLength: Int? = nil) -> (value: Int, form: Substring)? {
        for form in token.forms {
            if let value = parseAsciiInt(form[...], maxLength: maxLength, exactLength: exactLength) {
                return (value, form[...])
            }
        }
        return nil
    }




    private static func firstColonClock(of token: MatchToken)
        -> (hour: Int, minute: Int, writtenHour: Substring, form: String)? {
        for form in token.forms {
            let parts = form.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let h = parseAsciiInt(parts[0], maxLength: 2), (0...23).contains(h),
                  let mm = parseAsciiInt(parts[1], exactLength: 2), (0...59).contains(mm) else {
                continue
            }
            return (h, mm, parts[0], form)
        }
        return nil
    }








    private static func firstDay(of token: MatchToken, nextWeek: Bool, marked: Bool,
                                 today: CalendarDay, todayIsoWeekday: Int,
                                 calendar: Calendar) -> (day: CalendarDay, form: String)? {
        for form in token.forms {
            if let day = parseDay(form, nextWeek: nextWeek, marked: marked, today: today,
                                  todayIsoWeekday: todayIsoWeekday, calendar: calendar) {
                return (day, form)
            }
        }
        return nil
    }






    private static func tidy(_ title: String) -> String {
        let collapsed = wordsOf(title).joined(separator: " ")
        return collapsed.trimmingCharacters(in: CharacterSet(charactersIn: " ,;"))
    }












    private static let titleEndMarks: Set<Unicode.Scalar> = [".", "!", "?", ",", ";", "\u{2026}"]




























    static let invisibleKept: [ClosedRange<UInt32>] = [
        0x180B...0x180D, 0x180F...0x180F, 0x200C...0x200D, 0xFE00...0xFE0F,
        0xE0020...0xE007F, 0xE0100...0xE01EF,
    ]

    static func isInvisible(_ scalar: Unicode.Scalar) -> Bool {
        guard scalar.properties.isDefaultIgnorableCodePoint else { return false }
        return !invisibleKept.contains { $0.contains(scalar.value) }
    }

    private static func withoutZeroWidth(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: isInvisible) else { return text }
        return String(String.UnicodeScalarView(text.unicodeScalars.filter { !isInvisible($0) }))
    }



    private static func isAsciiDigit(_ scalar: Unicode.Scalar) -> Bool {
        (48...57).contains(scalar.value)
    }


    private static func wordsOf(_ text: String) -> [String] {
        text.unicodeScalars
            .split(whereSeparator: { Character($0).isWhitespace })
            .map { String(String.UnicodeScalarView($0)) }
    }









    private static func trimmingWhitespace(_ text: String) -> String {
        var scalars = Array(text.unicodeScalars)
        while let first = scalars.first, Character(first).isWhitespace { scalars.removeFirst() }
        while let last = scalars.last, Character(last).isWhitespace { scalars.removeLast() }
        return String(String.UnicodeScalarView(scalars))
    }





    private static func stripSentenceEnd(_ text: String) -> String {
        var out = trimmingWhitespace(text)
        while let last = out.unicodeScalars.last, titleEndMarks.contains(last) {
            out.unicodeScalars.removeLast()
            out = trimmingWhitespace(out)
        }
        return out
    }





    private static func buildTitle(rawTokens: [String], removedRange: Range<Int>?) -> String {
        let kept: [String]
        if let range = removedRange {
            kept = Array(rawTokens[..<range.lowerBound]) + Array(rawTokens[range.upperBound...])
        } else {
            kept = rawTokens
        }
        let cleaned = tidy(stripSentenceEnd(tidy(kept.joined(separator: " "))))
        if !cleaned.isEmpty {
            return cleaned
        }
        let full = rawTokens.joined(separator: " ")
        let cleanedFull = stripSentenceEnd(full)
        return cleanedFull.isEmpty ? full : cleanedFull
    }



    private struct CalendarDay {
        let year: Int
        let month: Int
        let day: Int
    }

    private struct ClockTime {
        let hour: Int
        let minute: Int




        var spokenHour: Int = 0
    }

    private struct TimeSpan {
        let range: Range<Int>
        let isDeadline: Bool
        let day: CalendarDay?
        let clock: ClockTime?



        var dayPartToken: String?
    }









    private static func resolveHalfOfDay(_ clock: ClockTime, day: CalendarDay, today: CalendarDay,
                                         now: Date, part: DayHalf?, calendar: Calendar) -> ClockTime {
        let spoken = clock.spokenHour
        guard (1...12).contains(spoken) else { return clock }
        let shift: Bool
        switch part {
        case .am:
            shift = false
        case .pm:



            shift = clock.hour != 12      
        case .night:


            shift = clock.hour >= 7       
        case .noon:
            shift = spoken <= 6           
        case nil:
            if spoken <= 6 {
                shift = true              
            } else if clock.hour == 12 {





                shift = false
            } else {





                let isToday = day.year == today.year && day.month == today.month
                    && day.day == today.day
                shift = isToday && (buildDate(day: day, clock: clock, calendar: calendar)
                    .map { $0 < now } ?? false)
            }
        }
        guard shift else { return clock }
        return ClockTime(hour: (clock.hour + 12) % 24, minute: clock.minute, spokenHour: spoken)
    }


    private static func findLongestTimeSpan(in tokens: [MatchToken], today: CalendarDay,
                                            todayIsoWeekday: Int, calendar: Calendar) -> TimeSpan? {
        var best: TimeSpan?
        for start in tokens.indices {
            guard let candidate = matchSpan(in: tokens, startingAt: start, today: today,
                                            todayIsoWeekday: todayIsoWeekday,
                                            calendar: calendar) else {
                continue
            }
            if best == nil || candidate.range.count > best!.range.count {
                best = candidate
            }
        }
        return best
    }

    private static func matchSpan(in tokens: [MatchToken], startingAt start: Int, today: CalendarDay,
                                  todayIsoWeekday: Int, calendar: Calendar) -> TimeSpan? {
        var j = start
        var isDeadline = false
        if j < tokens.count && tokens[j].leadsOn("bis") {
            isDeadline = true
            j += 1
            if j < tokens.count && tokens[j].leadsOn("zum") {
                j += 1
            }
        }

        var hasAm = false
        if j < tokens.count && (tokens[j].leadsOn("am") || tokens[j].leadsOn("den")) {
            hasAm = true
            j += 1
        }


        var day: CalendarDay?
        var dayEnd = -1

        var dayForm = ""
        if j + 1 < tokens.count, let nextWord = tokens[j].firstForm(in: nextWeekModifiers),
           !tokens[j].carriesMark(after: nextWord),
           let parsed = firstDay(of: tokens[j + 1], nextWeek: true, marked: isDeadline || hasAm,
                                 today: today, todayIsoWeekday: todayIsoWeekday, calendar: calendar) {
            day = parsed.day
            dayEnd = j + 1
            dayForm = parsed.form
            j += 2
        } else if j < tokens.count,
                  let parsed = firstDay(of: tokens[j], nextWeek: false, marked: isDeadline || hasAm,
                                        today: today, todayIsoWeekday: todayIsoWeekday,
                                        calendar: calendar) {
            day = parsed.day
            dayEnd = j
            dayForm = parsed.form
            j += 1
        }






        if hasAm && day == nil {
            return nil
        }









        var dayPartToken: String?







        var adverbNeedsClock = false
        if j < tokens.count {
            let adverb = tokens[j].firstForm(in: dayPartAdverbs)



            let dayIsOpen = day != nil && !tokens[dayEnd].carriesMark(after: dayForm)
            let noun = (adverb == nil && dayIsOpen) ? tokens[j].firstForm(in: dayParts) : nil
            if let word = adverb ?? noun {
                dayPartToken = word
                adverbNeedsClock = adverb != nil && day != nil && !dayIsOpen
                j += 1
            }
        }


        var clock: ClockTime?
        let beforeClock = j
        if j < tokens.count && tokens[j].leadsOn("um") {
            j += 1
        }
        if let parsedClock = parseClock(in: tokens, at: j) {
            clock = parsedClock.clock
            j += parsedClock.count








            if j < tokens.count, !tokens[j - 1].carriesMark(after: parsedClock.lastForm),
               let behind = tokens[j].firstForm(in: dayPartAdverbs) {
                dayPartToken = behind
                j += 1
            }
        } else {
            j = beforeClock
            if adverbNeedsClock {

                dayPartToken = nil
                j -= 1
            }
        }

        guard day != nil || clock != nil, j > start else {
            return nil
        }
        return TimeSpan(range: start..<j, isDeadline: isDeadline, day: day, clock: clock,
                        dayPartToken: dayPartToken)
    }






    private static func parseDay(_ token: String, nextWeek: Bool, marked: Bool, today: CalendarDay,
                                 todayIsoWeekday: Int, calendar: Calendar) -> CalendarDay? {
        if nextWeek {
            guard let targetIso = weekdays[token] else { return nil }

            let delta = 7 - todayIsoWeekday + targetIso
            return addingDays(delta, to: today, calendar: calendar)
        }

        switch token {
        case "heute":
            return today
        case "morgen":
            return addingDays(1, to: today, calendar: calendar)
        case "übermorgen":
            return addingDays(2, to: today, calendar: calendar)
        default:
            break
        }

        if let targetIso = weekdays[token] {
            let delta = (targetIso - todayIsoWeekday + 7) % 7
            return addingDays(delta, to: today, calendar: calendar)
        }












        let yearParts = token.split(separator: ".", omittingEmptySubsequences: false)
        if !token.hasSuffix("."), yearParts.count == 3,
           let d = parseAsciiInt(yearParts[0], maxLength: 2), (1...31).contains(d),
           let m = parseAsciiInt(yearParts[1], maxLength: 2), (1...12).contains(m),
           let y = parseAsciiInt(yearParts[2], exactLength: 4), y >= gregorianFromYear {
            return validatedDay(year: y, month: m, day: d, calendar: calendar)
        }

        guard token.hasSuffix(".") else { return nil }
        let body = token.dropLast()
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 1 {
            guard marked else { return nil }
            guard let d = parseAsciiInt(parts[0], maxLength: 2), (1...31).contains(d) else {
                return nil
            }
            let year: Int
            let month: Int
            if d < today.day {
                if today.month == 12 {
                    year = today.year + 1
                    month = 1
                } else {
                    year = today.year
                    month = today.month + 1
                }
            } else {
                year = today.year
                month = today.month
            }


            var y = year
            var m = month
            for _ in 0..<14 {
                if let found = validatedDay(year: y, month: m, day: d, calendar: calendar) {
                    return found
                }
                m += 1
                if m == 13 { m = 1; y += 1 }
            }
            return nil
        } else if parts.count == 2 {
            guard let d = parseAsciiInt(parts[0], maxLength: 2), (1...31).contains(d),
                  let m = parseAsciiInt(parts[1], maxLength: 2), (1...12).contains(m) else {
                return nil
            }




            var y = today.year



            for _ in 0..<9 {
                if let found = validatedDay(year: y, month: m, day: d, calendar: calendar),
                   (found.year, found.month, found.day) >= (today.year, today.month, today.day) {
                    return found
                }
                y += 1
            }
            return nil
        }
        return nil
    }











    private static func parseClock(in tokens: [MatchToken], at index: Int)
        -> (clock: ClockTime, count: Int, lastForm: String)? {
        guard index < tokens.count else { return nil }
        let token = tokens[index]

        if token.leadsOn("halb"), index + 1 < tokens.count,
           let said = firstInt(of: tokens[index + 1], maxLength: 2), (1...24).contains(said.value) {


            let count = (!tokens[index + 1].carriesMark(after: said.form)
                         && index + 2 < tokens.count
                         && tokens[index + 2].reads("uhr")) ? 3 : 2
            return (ClockTime(hour: said.value - 1, minute: 30,
                              spokenHour: spokenHour(of: said.form, hour: said.value)), count,
                    count == 3 ? "uhr" : String(said.form))
        }

        if let hour = firstInt(of: token, maxLength: 2), (0...23).contains(hour.value),
           !token.carriesMark(after: hour.form), index + 1 < tokens.count,
           tokens[index + 1].reads("uhr") {
            let said = spokenHour(of: hour.form, hour: hour.value)
            if !tokens[index + 1].carriesMark(after: "uhr"), index + 2 < tokens.count,
               let mm = firstInt(of: tokens[index + 2], exactLength: 2), (0...59).contains(mm.value) {
                return (ClockTime(hour: hour.value, minute: mm.value, spokenHour: said), 3,
                        String(mm.form))
            }
            return (ClockTime(hour: hour.value, minute: 0, spokenHour: said), 2, "uhr")
        }

        if let colon = firstColonClock(of: token) {
            let count = (!token.carriesMark(after: colon.form) && index + 1 < tokens.count
                         && tokens[index + 1].reads("uhr")) ? 2 : 1
            return (ClockTime(hour: colon.hour, minute: colon.minute,
                              spokenHour: spokenHour(of: colon.writtenHour, hour: colon.hour)),
                    count, count == 2 ? "uhr" : colon.form)
        }

        return nil
    }







    private static func spokenHour(of slice: Substring, hour: Int) -> Int {
        slice.count == 2 && slice.first == "0" ? 0 : hour
    }

    private static func parseAsciiInt(_ slice: Substring, maxLength: Int = 2,
                                      exactLength: Int? = nil) -> Int? {
        guard !slice.isEmpty else { return nil }
        if let exactLength {
            guard slice.count == exactLength else { return nil }
        } else {
            guard slice.count <= maxLength else { return nil }
        }
        var value = 0
        for scalar in slice.unicodeScalars {
            guard scalar.value >= 48 && scalar.value <= 57 else { return nil }
            value = value * 10 + Int(scalar.value - 48)
        }
        return value
    }



    private static func addingDays(_ days: Int, to day: CalendarDay, calendar: Calendar) -> CalendarDay? {

        var anchorComps = DateComponents()
        anchorComps.year = day.year
        anchorComps.month = day.month
        anchorComps.day = day.day
        anchorComps.hour = 12
        guard let anchor = calendar.date(from: anchorComps),
              let shifted = calendar.date(byAdding: .day, value: days, to: anchor) else {
            return nil
        }
        let comps = calendar.dateComponents([.year, .month, .day], from: shifted)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        return CalendarDay(year: y, month: m, day: d)
    }

    private static func validatedDay(year: Int, month: Int, day: Int, calendar: Calendar) -> CalendarDay? {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        guard let date = calendar.date(from: comps) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return CalendarDay(year: year, month: month, day: day)
    }

    private static func buildDate(day: CalendarDay, clock: ClockTime, calendar: Calendar) -> Date? {
        var comps = DateComponents()
        comps.year = day.year
        comps.month = day.month
        comps.day = day.day
        comps.hour = clock.hour
        comps.minute = clock.minute
        return calendar.date(from: comps)
    }



    private static func extractSignals(from matchTokens: [MatchToken]) -> (events: [String], verbs: [String]) {









        let words = matchTokens.map { $0.forList }
        var events: [String] = []
        var verbs: [String] = []

        for i in words.indices {
            let word = words[i]
            if eventWords.contains(word) {
                events.append(word)
            } else if matchTokens[i].leadsOn("mit"), i + 1 < words.count,
                      personWords.contains(words[i + 1]) {
                events.append("mit \(words[i + 1])")
            }
            if taskVerbs.contains(word) {
                verbs.append(word)
            }
        }
        return (events, verbs)
    }
}
