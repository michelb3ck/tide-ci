import Foundation
@testable import TideCore


enum Fx {
    static let berlin = TimeZone(identifier: "Europe/Berlin")!
    static let cal = TideCalendar.make(timeZone: berlin)


    static func at(_ text: String) -> Date {
        let f = DateFormatter()
        f.calendar = cal; f.timeZone = berlin; f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        guard let d = f.date(from: text) else { fatalError("bad fixture date \(text)") }
        return d
    }
    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    static func meta(_ n: Int, by writer: Writer = .server) -> RecordMeta {
        RecordMeta(id: id(n), createdAt: at("2027-01-01 08:00"), updatedAt: at("2027-01-01 08:00"),
                   updatedBy: writer, version: Int64(n), deleted: false)
    }
    static func area(_ n: Int = 1, name: String = "Uni") -> Area {
        Area(meta: meta(n), name: name, color: "#3366CC", sourceCalendarIds: ["cal-uni"],
             visibleByDefault: true, allowPlacement: true, allowMove: true,
             notifyEvents: true, notifyTasks: true, notifyLeadMin: 10, startBufferMin: 5, members: [])
    }
    static func kind(_ n: Int = 2, name: String = "study block", area: Int = 1) -> Kind {
        Kind(meta: meta(n), name: name, defaultAreaId: id(area), needsTick: true, isRoutine: false,
             defaultDurationMin: 90,
             learned: LearnedKindParams(durationMean: 95, durationSpread: 20, bufferBeforeMin: 10,
                                        bufferAfterMin: 15, prepMin: 0, maxBlockMin: 120),
             checklistTemplateId: nil, onTheWayNeed: .none, notifySilent: false)
    }
    static func task(_ n: Int = 3, title: String = "Lernen Analysis", kind: Int = 2, area: Int = 1) -> TideTask {
        TideTask(meta: meta(n), title: title, kindId: id(kind), areaId: id(area), durationMin: 90,
                 durationIsEstimate: false, deadline: at("2027-03-31 18:00"), deadlineHard: true,
                 important: false, pinnedStart: nil, repeatRuleId: nil, dependsOn: [],
                 groupId: nil, groupIndex: nil, groupTotal: nil,
                 status: .open, inboxQuestion: nil, note: "", subSteps: [], createdVia: .app,
                 sourceReminderId: nil)
    }
    static func event(_ n: Int = 4, title: String = "Vorlesung", start: String, end: String) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: title,
                      start: at(start), end: at(end), isAllDay: false, isBlocker: false)
    }
    static func snapshot() -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin",
                 dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: [area()], kinds: [kind()], tasks: [task()], slots: [],
                 events: [event(start: "2027-03-29 10:00", end: "2027-03-29 11:30")],
                 repeatRules: [], rules: [], autonomy: [])
    }
}
