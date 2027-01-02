import Foundation











public enum KindDraft {


    public static let startDurationMin = 30






    public static func empty(id: UUID = UUID(), now: Date, by writer: Writer) -> Kind {
        Kind(meta: RecordMeta(id: id, createdAt: now, updatedAt: now, updatedBy: writer,
                              version: 0, deleted: false),
             name: "", defaultAreaId: nil, needsTick: false, isRoutine: false,
             defaultDurationMin: startDurationMin,
             learned: .start(forDurationMin: startDurationMin),
             checklistTemplateId: nil, onTheWayNeed: .none, notifySilent: false)
    }


    public static let noAreaWord = "Keiner"









    public static let unknownAreaWord = "Unbekannt"


    public static func areaWord(for areaId: UUID?, in areas: [Area]) -> String {
        guard let areaId else { return noAreaWord }
        guard let area = areas.first(where: { $0.meta.id == areaId }) else { return unknownAreaWord }
        return area.name
    }














    public static func withRoutine(_ isRoutine: Bool, _ kind: Kind, tickBeforeRoutine: Bool) -> Kind {
        var out = kind
        out.isRoutine = isRoutine
        out.needsTick = isRoutine ? false : tickBeforeRoutine
        return out
    }








    public static func prepared(_ kind: Kind) -> Kind {
        var out = kind
        out.name = out.name.trimmingCharacters(in: .whitespaces)
        if out.isRoutine { out.needsTick = false }
        if out.learned.isUnmeasured { out.learned = .start(forDurationMin: out.defaultDurationMin) }
        return out
    }
}

extension LearnedKindParams {





    public static func start(forDurationMin duration: Int) -> LearnedKindParams {
        LearnedKindParams(durationMean: duration, durationSpread: 0, bufferBeforeMin: 0,
                          bufferAfterMin: 0, prepMin: 0, maxBlockMin: duration)
    }







    public var isUnmeasured: Bool { self == .start(forDurationMin: durationMean) }
}
