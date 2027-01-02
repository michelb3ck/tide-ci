import Foundation
import TideCore














enum TaskWords {

    static func duration(_ task: TideTask) -> String {
        task.durationIsEstimate ? "\(mark) \(task.durationMin) Min" : "\(task.durationMin) Min"
    }


    static func spokenDuration(_ task: TideTask) -> String {
        task.durationIsEstimate
            ? "\(spokenMark) \(task.durationMin) Minuten"
            : "\(task.durationMin) Minuten"
    }


    static func spokenDurationRow(_ task: TideTask) -> String {
        "Dauer: \(spokenDuration(task))"
    }





    static func kindWord(for kindId: UUID?, in kinds: [Kind]) -> String {
        guard let kindId else { return noKindWord }
        guard let kind = kinds.first(where: { $0.meta.id == kindId }) else {
            return KindDraft.unknownAreaWord
        }
        return kind.name
    }

    static let mark = "≈"
    static let spokenMark = "ungefähr"
    static let noKindWord = "Keine"
}
