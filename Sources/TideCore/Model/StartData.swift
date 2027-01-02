import Foundation



public enum StartData {

    public static func areas(at now: Date, by writer: Writer) -> [Area] {
        [
            Area(meta: meta("11111111-0000-4000-8000-000000000001", at: now, by: writer), name: "Uni", color: "#3366CC",
                 sourceCalendarIds: [], visibleByDefault: true, allowPlacement: true, allowMove: true,
                 notifyEvents: true, notifyTasks: true, notifyLeadMin: 10, startBufferMin: 0, members: []),
            Area(meta: meta("11111111-0000-4000-8000-000000000002", at: now, by: writer), name: "Arbeit", color: "#E07A2F",
                 sourceCalendarIds: [], visibleByDefault: true, allowPlacement: true, allowMove: true,
                 notifyEvents: true, notifyTasks: true, notifyLeadMin: 10, startBufferMin: 0, members: []),
            Area(meta: meta("11111111-0000-4000-8000-000000000003", at: now, by: writer), name: "Privat", color: "#2E9E6B",
                 sourceCalendarIds: [], visibleByDefault: true, allowPlacement: true, allowMove: true,
                 notifyEvents: true, notifyTasks: true, notifyLeadMin: 10, startBufferMin: 0, members: []),
            Area(meta: meta("11111111-0000-4000-8000-000000000004", at: now, by: writer), name: "Familie", color: "#B5558F",
                 sourceCalendarIds: [], visibleByDefault: true, allowPlacement: true, allowMove: true,
                 notifyEvents: true, notifyTasks: true, notifyLeadMin: 10, startBufferMin: 0, members: [])
        ]
    }














    public static func kinds(at now: Date, by writer: Writer) -> [Kind] {
        let uni = id("11111111-0000-4000-8000-000000000001")
        let privat = id("11111111-0000-4000-8000-000000000003")
        return [
            kind("22222222-0000-4000-8000-000000000001", "Sport", privat, false, true, 90, .none, now, writer),
            kind("22222222-0000-4000-8000-000000000002", "Vorlesung", uni, false, false, 90, .none, now, writer),
            kind("22222222-0000-4000-8000-000000000003", "Lernblock", uni, true, false, 90, .none, now, writer),
            kind("22222222-0000-4000-8000-000000000004", "Musik üben", privat, true, false, 45, .none, now, writer),
            kind("22222222-0000-4000-8000-000000000005", "Lesen", privat, true, false, 45, .reading, now, writer),
            kind("22222222-0000-4000-8000-000000000006", "Treffen/Feier", privat, false, false, 180, .none, now, writer),
            kind("22222222-0000-4000-8000-000000000007", "Arzt/Termin", privat, false, false, 60, .none, now, writer),
            kind("22222222-0000-4000-8000-000000000008", "Besorgung", privat, true, false, 30, .none, now, writer),
            kind("22222222-0000-4000-8000-000000000009", "Haushalt", privat, true, false, 30, .none, now, writer),
            kind("22222222-0000-4000-8000-000000000010", "Fahrt", nil, false, false, 30, .none, now, writer)
        ]
    }

    private static func kind(_ recordId: String, _ name: String, _ areaId: UUID?, _ needsTick: Bool,
                             _ isRoutine: Bool, _ duration: Int, _ need: OnTheWayNeed,
                             _ now: Date, _ writer: Writer) -> Kind {
        Kind(meta: meta(recordId, at: now, by: writer), name: name,
             defaultAreaId: areaId, needsTick: needsTick, isRoutine: isRoutine,
             defaultDurationMin: duration,
             learned: LearnedKindParams(durationMean: duration, durationSpread: 0, bufferBeforeMin: 0,
                                        bufferAfterMin: 0, prepMin: 0, maxBlockMin: duration),
             checklistTemplateId: nil, onTheWayNeed: need, notifySilent: false)
    }

    private static func meta(_ value: String, at now: Date, by writer: Writer) -> RecordMeta {
        RecordMeta(id: id(value), createdAt: now, updatedAt: now, updatedBy: writer, version: 0, deleted: false)
    }

    private static func id(_ value: String) -> UUID {
        UUID(uuidString: value)!
    }
}
