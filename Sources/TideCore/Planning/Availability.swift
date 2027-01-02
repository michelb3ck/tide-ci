import Foundation


public struct TimeWindow: Codable, Hashable, Sendable {
    public var start: Date
    public var end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }


    public var minutes: Int {
        let seconds = end.timeIntervalSince(start)
        guard seconds > 0, seconds.isFinite else { return 0 }
        return Int(seconds / 60)
    }
}



struct BufferEdge: Sendable {
    var at: Date
    var buffer: Int
}








public struct AvailabilityCache: Sendable {
    fileprivate let from: Date
    fileprivate let to: Date





    fileprivate private(set) var pad: Int
    fileprivate let sleep: [TimeWindow]
    fileprivate let kindByTask: [UUID: Kind]

    fileprivate var busy: [TimeWindow]

    fileprivate var ends: [BufferEdge]

    fileprivate var starts: [BufferEdge]


    fileprivate var addedBlocks: [Availability.Neighbour] = []


    public init(_ snapshot: Snapshot, from: Date, to: Date) {
        let pad = Availability.maxKindBuffer(snapshot)
        self.pad = pad
        let padded = Double(pad) * 60
        self.from = from.addingTimeInterval(-padded)
        self.to = to.addingTimeInterval(padded)
        self.sleep = Availability.sleepBlocks(snapshot, from: self.from, to: self.to)
        self.kindByTask = Availability.kindByTask(snapshot)
        let raw = Availability.rawBusy(snapshot, from: self.from, to: self.to, sleep: self.sleep)
        self.busy = Availability.merge(raw)
        let neighbours = Availability.neighbourBlocks(snapshot, from: self.from, to: self.to,
                                                      sleep: self.sleep, kindByTask: self.kindByTask)
        self.ends = neighbours.map { BufferEdge(at: $0.window.end, buffer: $0.bufferAfter) }
            .sorted { $0.at < $1.at }
        self.starts = neighbours.map { BufferEdge(at: $0.window.start, buffer: $0.bufferBefore) }
            .sorted { $0.at < $1.at }
    }


    fileprivate func covers(_ from: Date, _ to: Date) -> Bool { self.from <= from && to <= self.to }




    public mutating func add(_ window: TimeWindow, bufferBefore: Int, bufferAfter: Int) {
        guard window.start < window.end else { return }


        pad = max(pad, max(0, bufferBefore), max(0, bufferAfter))
        mergeIn(window)
        insert(BufferEdge(at: window.end, buffer: max(0, bufferAfter)), into: &ends)
        insert(BufferEdge(at: window.start, buffer: max(0, bufferBefore)), into: &starts)
        addedBlocks.append(Availability.Neighbour(window: window,
                                                  bufferBefore: max(0, bufferBefore),
                                                  bufferAfter: max(0, bufferAfter)))
    }




    fileprivate func addedBlocks(from: Date, to: Date) -> [Availability.Neighbour] {
        addedBlocks.compactMap { block in
            let start = max(block.window.start, from)
            let end = min(block.window.end, to)
            guard start < end else { return nil }
            return Availability.Neighbour(window: TimeWindow(start: start, end: end),
                                          bufferBefore: block.bufferBefore,
                                          bufferAfter: block.bufferAfter)
        }
    }


    fileprivate func firstBusy(endingAfter date: Date) -> Int {
        firstBusy { $0.end <= date }
    }


    private func firstBusy(endingAtOrAfter date: Date) -> Int {
        firstBusy { $0.end < date }
    }


    private func firstBusy(_ before: (TimeWindow) -> Bool) -> Int {
        var low = 0
        var high = busy.count
        while low < high {
            let mid = low + (high - low) / 2
            if before(busy[mid]) { low = mid + 1 } else { high = mid }
        }
        return low
    }



    private mutating func mergeIn(_ window: TimeWindow) {
        let first = firstBusy(endingAtOrAfter: window.start)
        var start = window.start
        var end = window.end
        var last = first
        while last < busy.count, busy[last].start <= end {
            start = min(start, busy[last].start)
            end = max(end, busy[last].end)
            last += 1
        }
        busy.replaceSubrange(first..<last, with: CollectionOfOne(TimeWindow(start: start, end: end)))
    }

    private func insert(_ edge: BufferEdge, into edges: inout [BufferEdge]) {
        var low = 0
        var high = edges.count
        while low < high {
            let mid = low + (high - low) / 2
            if edges[mid].at < edge.at { low = mid + 1 } else { high = mid }
        }
        edges.insert(edge, at: low)
    }
}


public enum Availability {


    public static func busyBlocks(_ snapshot: Snapshot, from: Date, to: Date,
                                  cache: AvailabilityCache? = nil) -> [TimeWindow] {
        var out: [TimeWindow] = []
        forEachBusyBlock(snapshot, from: from, to: to, cache: cache) { out.append($0); return true }
        return out
    }



    public static func freeWindows(_ snapshot: Snapshot, from: Date, to: Date,
                                   cache: AvailabilityCache? = nil) -> [TimeWindow] {
        var out: [TimeWindow] = []
        forEachFreeWindow(snapshot, from: from, to: to, cache: cache) { out.append($0); return true }
        return out
    }






    public static func earliestFit(_ snapshot: Snapshot, kind: Kind?, minutes: Int, from: Date, to: Date,
                                   cache: AvailabilityCache? = nil) -> TimeWindow? {
        guard minutes > 0, from < to else { return nil }

        let rawBefore = max(0, kind?.learned.bufferBeforeMin ?? 0)
        let rawAfter = max(0, kind?.learned.bufferAfterMin ?? 0)







        let padMinutes = max(rawBefore, rawAfter, cache?.pad ?? maxKindBuffer(snapshot))
        let near = padMinutes > 0
            ? neighbourhood(snapshot, from: from, to: to, pad: padMinutes, cache: cache)
            : .none

        var found: TimeWindow?
        forEachFreeWindow(snapshot, from: from, to: to, cache: cache) { window in
            let before = near.needed(rawBefore, before: window.start, cap: padMinutes)
            let after = near.needed(rawAfter, after: window.end, cap: padMinutes)
            let requiredSeconds = (Double(before) + Double(minutes) + Double(after)) * 60
            guard window.end.timeIntervalSince(window.start) >= requiredSeconds else { return true }

            let slotStart = window.start.addingTimeInterval(Double(before) * 60)
            found = TimeWindow(start: slotStart, end: slotStart.addingTimeInterval(Double(minutes) * 60))
            return false
        }
        return found
    }






    private static func forEachBusyBlock(_ snapshot: Snapshot, from: Date, to: Date,
                                         cache: AvailabilityCache?, _ body: (TimeWindow) -> Bool) {
        guard from < to else { return }
        if let cache, cache.covers(from, to) {
            var index = cache.firstBusy(endingAfter: from)
            while index < cache.busy.count {
                let block = cache.busy[index]
                if block.start >= to { return }
                let clipped = TimeWindow(start: max(block.start, from), end: min(block.end, to))
                if clipped.start < clipped.end, !body(clipped) { return }
                index += 1
            }
            return
        }
        var raw = rawBusy(snapshot, from: from, to: to,
                          sleep: sleep(snapshot, from: from, to: to, cache: cache))
        raw.append(contentsOf: cache?.addedBlocks(from: from, to: to).map(\.window) ?? [])
        for block in merge(raw) {
            if !body(block) { return }
        }
    }




    private static func forEachFreeWindow(_ snapshot: Snapshot, from: Date, to: Date,
                                          cache: AvailabilityCache?, _ body: (TimeWindow) -> Bool) {
        guard from < to else { return }
        var cursor = from
        var stopped = false

        forEachBusyBlock(snapshot, from: from, to: to, cache: cache) { block in
            if block.start > cursor {
                let gap = TimeWindow(start: cursor, end: block.start)
                if gap.minutes >= 1, !body(gap) { stopped = true; return false }
            }
            if block.end > cursor { cursor = block.end }
            return true
        }
        guard !stopped else { return }

        if cursor < to {
            let tail = TimeWindow(start: cursor, end: to)
            if tail.minutes >= 1 { _ = body(tail) }
        }
    }





    struct Neighbour: Sendable {
        var window: TimeWindow
        var bufferBefore: Int
        var bufferAfter: Int
    }



    private struct Neighbourhood {
        var ends: [BufferEdge]
        var starts: [BufferEdge]
        static let none = Neighbourhood(ends: [], starts: [])






        func needed(_ buffer: Int, before date: Date, cap: Int) -> Int {
            var need = 0
            var index = Neighbourhood.lowerBound(ends, date.addingTimeInterval(-Double(cap) * 60))
            while index < ends.count, ends[index].at <= date {
                let required = max(buffer, ends[index].buffer)
                if required > 0 {
                    let gap = Int(date.timeIntervalSince(ends[index].at) / 60)
                    need = max(need, required - gap)
                }
                index += 1
            }
            return max(0, need)
        }


        func needed(_ buffer: Int, after date: Date, cap: Int) -> Int {
            var need = 0
            let limit = date.addingTimeInterval(Double(cap) * 60)
            var index = Neighbourhood.lowerBound(starts, date)
            while index < starts.count, starts[index].at <= limit {
                let required = max(buffer, starts[index].buffer)
                if required > 0 {
                    let gap = Int(starts[index].at.timeIntervalSince(date) / 60)
                    need = max(need, required - gap)
                }
                index += 1
            }
            return max(0, need)
        }


        private static func lowerBound(_ edges: [BufferEdge], _ date: Date) -> Int {
            var low = 0
            var high = edges.count
            while low < high {
                let mid = low + (high - low) / 2
                if edges[mid].at < date { low = mid + 1 } else { high = mid }
            }
            return low
        }
    }




    private static func neighbourhood(_ snapshot: Snapshot, from: Date, to: Date, pad: Int,
                                      cache: AvailabilityCache?) -> Neighbourhood {
        let reach = Double(pad) * 60
        if let cache, cache.pad >= pad,
           cache.covers(from.addingTimeInterval(-reach), to.addingTimeInterval(reach)) {
            return Neighbourhood(ends: cache.ends, starts: cache.starts)
        }
        let paddedFrom = from.addingTimeInterval(-reach)
        let paddedTo = to.addingTimeInterval(reach)
        var blocks = neighbourBlocks(snapshot, from: paddedFrom, to: paddedTo,
                                     sleep: sleep(snapshot, from: paddedFrom, to: paddedTo, cache: cache),
                                     kindByTask: cache?.kindByTask ?? kindByTask(snapshot))
        blocks.append(contentsOf: cache?.addedBlocks(from: paddedFrom, to: paddedTo) ?? [])
        return Neighbourhood(ends: blocks.map { BufferEdge(at: $0.window.end, buffer: $0.bufferAfter) }
                                        .sorted { $0.at < $1.at },
                             starts: blocks.map { BufferEdge(at: $0.window.start, buffer: $0.bufferBefore) }
                                        .sorted { $0.at < $1.at })
    }



    static func neighbourBlocks(_ snapshot: Snapshot, from: Date, to: Date,
                                sleep: [TimeWindow], kindByTask: [UUID: Kind]) -> [Neighbour] {
        guard from < to else { return [] }
        var result: [Neighbour] = []

        var plain: [TimeWindow] = sleep
        for event in snapshot.events {
            if event.isAllDay && !event.isBlocker { continue }
            appendClipped(start: event.start, end: event.end, from: from, to: to, into: &plain)
        }
        for window in plain {
            result.append(Neighbour(window: window, bufferBefore: 0, bufferAfter: 0))
        }

        for slot in snapshot.slots {
            if slot.meta.deleted { continue }
            guard slot.state == .planned || slot.state == .running else { continue }
            var clipped: [TimeWindow] = []
            appendClipped(start: slot.start, end: slot.end, from: from, to: to, into: &clipped)
            let learned = kindByTask[slot.taskId]?.learned
            for window in clipped {
                result.append(Neighbour(window: window,
                                        bufferBefore: max(0, learned?.bufferBeforeMin ?? 0),
                                        bufferAfter: max(0, learned?.bufferAfterMin ?? 0)))
            }
        }
        return result
    }





    static func maxKindBuffer(_ snapshot: Snapshot) -> Int {
        snapshot.kinds.reduce(0) { best, kind in
            max(best, max(0, kind.learned.bufferBeforeMin), max(0, kind.learned.bufferAfterMin))
        }
    }


    static func kindByTask(_ snapshot: Snapshot) -> [UUID: Kind] {
        var byTask: [UUID: Kind] = [:]
        let kindsById = Dictionary(snapshot.kinds.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        for task in snapshot.tasks {
            if let id = task.kindId, let kind = kindsById[id] { byTask[task.meta.id] = kind }
        }
        return byTask
    }



    static func rawBusy(_ snapshot: Snapshot, from: Date, to: Date, sleep: [TimeWindow]) -> [TimeWindow] {
        guard from < to else { return [] }
        var raw: [TimeWindow] = []


        raw.append(contentsOf: sleep)


        for event in snapshot.events {
            if event.isAllDay && !event.isBlocker { continue }
            appendClipped(start: event.start, end: event.end, from: from, to: to, into: &raw)
        }


        for slot in snapshot.slots {
            if slot.meta.deleted { continue }
            guard slot.state == .planned || slot.state == .running else { continue }
            appendClipped(start: slot.start, end: slot.end, from: from, to: to, into: &raw)
        }

        return raw
    }


    private static func sleep(_ snapshot: Snapshot, from: Date, to: Date,
                              cache: AvailabilityCache?) -> [TimeWindow] {
        if let cache, cache.covers(from, to) {
            var out: [TimeWindow] = []
            for window in cache.sleep {
                appendClipped(start: window.start, end: window.end, from: from, to: to, into: &out)
            }
            return out
        }
        return sleepBlocks(snapshot, from: from, to: to)
    }


    static func sleepBlocks(_ snapshot: Snapshot, from: Date, to: Date) -> [TimeWindow] {
        guard from < to else { return [] }
        let timeZone = snapshot.timeZone ?? TimeZone(secondsFromGMT: 0)!
        let calendar = TideCalendar.make(timeZone: timeZone)
        var out: [TimeWindow] = []
        appendSleepBlocks(limits: snapshot.dayLimits, calendar: calendar, from: from, to: to, into: &out)
        return out
    }

    private static func appendSleepBlocks(
        limits: DayLimits,
        calendar: Calendar,
        from: Date,
        to: Date,
        into result: inout [TimeWindow]
    ) {
        let wake = min(max(limits.wakeMinute, 0), 1440)
        let sleep = min(max(limits.sleepMinute, 0), 1440)

        var dayStart = calendar.startOfDay(for: from)
        while dayStart < to {
            guard let rawNext = calendar.date(byAdding: .day, value: 1, to: dayStart) else { break }
            let nextDayStart = calendar.startOfDay(for: rawNext)
            guard nextDayStart > dayStart else { break }

            if wake < sleep {
                let wakeDate = time(ofDay: wake, on: dayStart, nextDayStart: nextDayStart, calendar: calendar)
                let sleepDate = time(ofDay: sleep, on: dayStart, nextDayStart: nextDayStart, calendar: calendar)
                appendClipped(start: dayStart, end: wakeDate, from: from, to: to, into: &result)
                appendClipped(start: sleepDate, end: nextDayStart, from: from, to: to, into: &result)
            } else if sleep < wake {
                let sleepDate = time(ofDay: sleep, on: dayStart, nextDayStart: nextDayStart, calendar: calendar)
                let wakeDate = time(ofDay: wake, on: dayStart, nextDayStart: nextDayStart, calendar: calendar)
                appendClipped(start: sleepDate, end: wakeDate, from: from, to: to, into: &result)
            } else {
                appendClipped(start: dayStart, end: nextDayStart, from: from, to: to, into: &result)
            }

            dayStart = nextDayStart
        }
    }

    private static func time(ofDay minuteOfDay: Int, on dayStart: Date, nextDayStart: Date, calendar: Calendar) -> Date {
        if minuteOfDay <= 0 { return dayStart }
        if minuteOfDay >= 1440 { return nextDayStart }
        var comps = calendar.dateComponents([.year, .month, .day], from: dayStart)
        comps.timeZone = calendar.timeZone
        comps.hour = minuteOfDay / 60
        comps.minute = minuteOfDay % 60
        comps.second = 0
        comps.nanosecond = 0
        guard let resolved = calendar.date(from: comps) else {
            return min(dayStart.addingTimeInterval(Double(minuteOfDay) * 60), nextDayStart)
        }
        return min(max(resolved, dayStart), nextDayStart)
    }

    private static func appendClipped(
        start: Date,
        end: Date,
        from: Date,
        to: Date,
        into result: inout [TimeWindow]
    ) {
        guard start < end else { return }
        let clippedStart = max(start, from)
        let clippedEnd = min(end, to)
        guard clippedStart < clippedEnd else { return }
        result.append(TimeWindow(start: clippedStart, end: clippedEnd))
    }

    static func merge(_ spans: [TimeWindow]) -> [TimeWindow] {
        guard !spans.isEmpty else { return [] }
        let sorted = spans.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.end < $1.end
        }
        var merged: [TimeWindow] = []
        merged.reserveCapacity(sorted.count)
        for span in sorted {
            if let last = merged.last, span.start <= last.end {
                if span.end > last.end {
                    merged[merged.count - 1].end = span.end
                }
            } else {
                merged.append(span)
            }
        }
        return merged
    }
}
