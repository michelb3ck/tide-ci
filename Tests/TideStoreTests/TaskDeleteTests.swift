import Foundation
import XCTest
import GRDB
import TideCore
@testable import TideStore













final class TaskDeleteTests: XCTestCase {

    private let clock = TestClock()
    private let zone = TimeZone(identifier: "Europe/Berlin")!

    private func store() throws -> LocalStore {
        try LocalStore.inMemory(deviceId: "iphone", now: clock.fn)
    }

    private func meta(_ id: UUID) -> RecordMeta {
        RecordMeta(id: id, createdAt: clock.now, updatedAt: clock.now,
                   updatedBy: .device("iphone"), version: 0, deleted: false)
    }

    private func task(_ id: UUID, _ title: String) -> TideTask {
        TideTask(meta: meta(id), title: title, kindId: nil, areaId: nil, durationMin: 120,
                 durationIsEstimate: false, deadline: nil, deadlineHard: false, important: false,
                 pinnedStart: nil, repeatRuleId: nil, dependsOn: [], groupId: nil, groupIndex: nil,
                 groupTotal: nil, status: .planned, inboxQuestion: nil, note: "", subSteps: [],
                 createdVia: .app, sourceReminderId: nil)
    }

    private func slot(_ id: UUID, task taskId: UUID, _ from: String, _ to: String,
                      _ state: SlotState = .planned) -> Slot {
        Slot(meta: meta(id), taskId: taskId, start: at(from), end: at(to),
             ekEventId: nil, state: state, movedBy: nil)
    }

    private func at(_ text: String) -> Date {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        f.timeZone = zone
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.date(from: text)!
    }

    private func liveSlots(_ s: LocalStore) throws -> [Slot] {
        try s.records("slot").map { try $0.decode(Slot.self) }
    }

    private func liveTasks(_ s: LocalStore) throws -> [TideTask] {
        try s.records("task").map { try $0.decode(TideTask.self) }
    }



    func test_deletingATaskClearsEverySlotThatPointsAtIt() throws {
        let s = try store()
        let gone = UUID(), stays = UUID()
        let slotA = UUID(), slotB = UUID(), slotOther = UUID()
        _ = try s.save(task(gone, "Essay"), as: "task")
        _ = try s.save(task(stays, "Einkaufen"), as: "task")
        _ = try s.save(slot(slotA, task: gone, "2027-01-15 10:00", "2027-01-15 11:00"), as: "slot")
        _ = try s.save(slot(slotB, task: gone, "2027-01-15 14:00", "2027-01-15 15:00", .done), as: "slot")
        _ = try s.save(slot(slotOther, task: stays, "2027-01-15 16:00", "2027-01-15 17:00"), as: "slot")
        clock.advance(60)

        let cleared = try TaskDelete.delete(gone, in: s)

        XCTAssertEqual(Set(cleared), [slotA, slotB], "both slots of the deleted task are reported")
        XCTAssertEqual(try liveSlots(s).map(\.meta.id), [slotOther],
                       "only the other task's slot is still live")
        XCTAssertEqual(try liveTasks(s).map(\.meta.id), [stays], "the task itself is a tombstone")
    }










    func test_aSlotThatIsAlreadyATombstoneIsNotDeletedASecondTime() throws {
        let s = try store()
        let gone = UUID()
        let live = UUID(), already = UUID()
        _ = try s.save(task(gone, "Essay"), as: "task")
        _ = try s.save(slot(live, task: gone, "2027-01-15 10:00", "2027-01-15 11:00"), as: "slot")
        _ = try s.save(slot(already, task: gone, "2027-01-15 14:00", "2027-01-15 15:00"), as: "slot")
        clock.advance(60)
        try s.delete("slot", already)
        let before = try XCTUnwrap(s.record("slot", already), "the tombstone is gone from the store")
        XCTAssertEqual(before.meta.deleted, true, "the premise: that slot is a tombstone already")
        clock.advance(60)

        let cleared = try TaskDelete.delete(gone, in: s)

        XCTAssertEqual(cleared, [live], "only the slot that was still live is reported")
        let after = try XCTUnwrap(s.record("slot", already))
        XCTAssertEqual(after.meta.version, before.meta.version,
                       "the tombstone's version rose, so the record goes round the sync again")
        XCTAssertEqual(after.meta.updatedAt, before.meta.updatedAt,
                       "and it was written again at the new clock")
    }



    func test_aDeletedTasksTimeIsFreeAgainAndTheSnapshotIsValid() throws {
        let s = try store()
        let gone = UUID()
        _ = try s.save(task(gone, "Essay"), as: "task")
        _ = try s.save(slot(UUID(), task: gone, "2027-01-15 10:00", "2027-01-15 12:00"), as: "slot")
        clock.advance(60)

        try TaskDelete.delete(gone, in: s)

        let snapshot = Snapshot(timeZoneId: zone.identifier,
                                dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                                areas: [], kinds: [], tasks: try liveTasks(s),
                                slots: try liveSlots(s), events: [],
                                repeatRules: [], rules: [], autonomy: [])
        XCTAssertEqual(snapshot.validate(), [], "no dangling slot is left behind")

        let day = CalendarViews.day(snapshot, on: at("2027-01-15 00:00"), filter: nil)
        XCTAssertEqual(day.load.plannedMinutes, 0, "nothing is planned on that day any more")
        XCTAssertEqual(day.load.availableMinutes, 16 * 60,
                       "the whole waking day is available again, not 14 hours")
        XCTAssertEqual(day.load.freeMinutes, 16 * 60, "and all of it is free")
    }
}
