import Foundation


public enum Repeats {

    public struct Due: Hashable, Sendable {
        public var due: Date
        public var appears: Date
        public var owed: Int

        public init(due: Date, appears: Date, owed: Int) {
            self.due = due
            self.appears = appears
            self.owed = owed
        }
    }



    public static func next(_ rule: RepeatRule, after: Date, doneDates: Array<Date>,
                            in timeZone: TimeZone) -> Due? {
        guard RepeatRule.problem(rule.type, leadDays: rule.leadDays) == nil else { return nil }
        let calendar = TideCalendar.make(timeZone: timeZone)
        let due: Date
        let owed: Int

        switch rule.type {
        case let .fixed(isoWeekday, minuteOfDay):

            let weekday = isoWeekday % 7 + 1
            var matching = DateComponents()
            matching.weekday = weekday
            matching.hour = minuteOfDay / 60
            matching.minute = minuteOfDay % 60
            matching.second = 0
            guard let next = calendar.nextDate(after: after, matching: matching,
                                               matchingPolicy: .nextTimePreservingSmallerComponents,
                                               direction: .forward) else { return nil }
            due = next
            owed = 1

        case let .sinceDone(intervalDays):







            if let latestCompletion = doneDates.max() {
                guard let next = calendar.date(byAdding: .day, value: intervalDays, to: latestCompletion) else {
                    return nil
                }
                due = next
            } else {

                due = after
            }
            owed = 1

        case let .countPerPeriod(count, periodDays):

            let anchorDay = calendar.startOfDay(for: rule.meta.createdAt)
            let afterDay = calendar.startOfDay(for: after)





            guard let anchorOrdinal = calendar.ordinality(of: .day, in: .era, for: anchorDay),
                  let afterOrdinal = calendar.ordinality(of: .day, in: .era, for: afterDay) else {
                return nil
            }
            let dayOffset = afterOrdinal - anchorOrdinal
            let periodIndex = Int(floor(Double(dayOffset) / Double(periodDays)))
            let periodOffset = periodIndex * periodDays




            guard let periodStartRaw = calendar.date(byAdding: .day, value: periodOffset, to: anchorDay),
                  let periodEndRaw = calendar.date(byAdding: .day, value: periodDays,
                                                   to: calendar.startOfDay(for: periodStartRaw)) else {
                return nil
            }
            let periodStart = calendar.startOfDay(for: periodStartRaw)
            let periodEnd = calendar.startOfDay(for: periodEndRaw)
            let doneInPeriod = doneDates.reduce(into: 0) { total, date in
                if date >= periodStart && date < periodEnd { total += 1 }
            }
            if doneInPeriod >= count {
                due = periodEnd
                owed = count
            } else {
                let instanceDay = Int(floor(Double(doneInPeriod) * Double(periodDays) / Double(count)))
                guard let plannedDayRaw = calendar.date(byAdding: .day, value: instanceDay, to: periodStart) else {
                    return nil
                }
                due = max(calendar.startOfDay(for: plannedDayRaw), afterDay)
                owed = count - doneInPeriod
            }
        }


        guard let appears = calendar.date(byAdding: .day, value: -rule.leadDays, to: due) else { return nil }
        return Due(due: due, appears: appears, owed: owed)
    }



    public static func doneDates(_ task: TideTask, in snapshot: Snapshot) -> Array<Date> {
        snapshot.slots
            .filter { $0.taskId == task.meta.id && $0.state == .done && !$0.meta.deleted }
            .map(\.end)
            .sorted()
    }






    public static func next(for task: TideTask, in snapshot: Snapshot, now: Date) -> Due? {
        guard !task.meta.deleted,
              let ruleId = task.repeatRuleId,
              let rule = snapshot.repeatRules.first(where: { $0.meta.id == ruleId }),
              !rule.meta.deleted,
              let timeZone = snapshot.timeZone else { return nil }
        return next(rule, after: now, doneDates: doneDates(task, in: snapshot), in: timeZone)
    }
}
