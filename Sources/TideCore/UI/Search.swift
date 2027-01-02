import Foundation





public enum SearchField: String, Codable, CaseIterable, Hashable, Sendable {
    case title, note, subStep, inboxQuestion
}






public struct SearchHit: Hashable, Sendable {
    public enum Item: Hashable, Sendable {
        case task(id: UUID, status: TaskStatus)
        case event(ekEventId: String, isBlocker: Bool)
    }

    public var item: Item

    public var title: String


    public var areaId: UUID?

    public var matched: [SearchField]


    public var time: Date?

    public init(item: Item, title: String, areaId: UUID?, matched: [SearchField], time: Date?) {
        self.item = item
        self.title = title
        self.areaId = areaId
        self.matched = matched
        self.time = time
    }
}


public struct SearchResult: Hashable, Sendable {
    public var hits: [SearchHit]

    public var total: Int

    public init(hits: [SearchHit], total: Int) {
        self.hits = hits
        self.total = total
    }
}


public enum Search {
    private static let foldLocale = Locale(identifier: "de_DE")









    public static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: foldLocale)
    }










    public static func hits(in snapshot: Snapshot, query: String, filter: AreaFilter?,
                            now: Date, limit: Int?) -> SearchResult {
        let words = query.split(whereSeparator: { $0.isWhitespace })
            .map { fold(String($0)) }
            .filter { !$0.isEmpty }
        guard !words.isEmpty else {
            return SearchResult(hits: [], total: 0)
        }

        let visibleAreas = filter?.visibleAreas(snapshot.areas)
            ?? snapshot.areas.filter { !$0.meta.deleted }
        let visibleAreaIds = Set(visibleAreas.map(\.meta.id))

        var eventAreaByCalendar: [String: UUID] = [:]
        for area in snapshot.areas where !area.meta.deleted {
            for calendarId in area.sourceCalendarIds where eventAreaByCalendar[calendarId] == nil {
                eventAreaByCalendar[calendarId] = area.meta.id
            }
        }

        var earliestSlotByTask: [UUID: Date] = [:]
        for slot in snapshot.slots where !slot.meta.deleted && (slot.state == .planned || slot.state == .running) {
            if let existing = earliestSlotByTask[slot.taskId] {
                if slot.start < existing {
                    earliestSlotByTask[slot.taskId] = slot.start
                }
            } else {
                earliestSlotByTask[slot.taskId] = slot.start
            }
        }

        let candidateTasks = filter?.visibleTasks(snapshot.tasks, areas: snapshot.areas) ?? snapshot.tasks
        let candidateEvents = filter?.visibleEvents(snapshot.events, areas: snapshot.areas) ?? snapshot.events

        var ranked: [RankedHit] = []

        for task in candidateTasks {
            guard !task.meta.deleted else { continue }
            switch task.status {
            case .inbox, .open, .planned, .done:
                break
            case .dropped:
                continue
            }

            let foldedTitle = fold(task.title)
            let foldedNote = task.note.isEmpty ? "" : fold(task.note)
            let foldedSubSteps = task.subSteps.map { fold($0.text) }
            let foldedInboxQuestion = task.inboxQuestion.map(fold)

            var matchedTitle = false
            var matchedNote = false
            var matchedSubStep = false
            var matchedInboxQuestion = false
            var allMatched = true
            var allInTitle = true

            for word in words {
                let inTitle = foldedTitle.contains(word)
                let inNote = !foldedNote.isEmpty && foldedNote.contains(word)
                let inSubStep = foldedSubSteps.contains { $0.contains(word) }
                let inInboxQuestion = foldedInboxQuestion?.contains(word) ?? false

                if !(inTitle || inNote || inSubStep || inInboxQuestion) {
                    allMatched = false
                    break
                }
                if inTitle {
                    matchedTitle = true
                } else {
                    allInTitle = false
                }
                if inNote { matchedNote = true }
                if inSubStep { matchedSubStep = true }
                if inInboxQuestion { matchedInboxQuestion = true }
            }
            guard allMatched else { continue }

            var matched: [SearchField] = []
            if matchedTitle { matched.append(.title) }
            if matchedNote { matched.append(.note) }
            if matchedSubStep { matched.append(.subStep) }
            if matchedInboxQuestion { matched.append(.inboxQuestion) }

            let areaId = task.areaId.flatMap { visibleAreaIds.contains($0) ? $0 : nil }
            let time = earliestSlotByTask[task.meta.id] ?? task.pinnedStart ?? task.deadline
            let hit = SearchHit(item: .task(id: task.meta.id, status: task.status),
                                title: task.title,
                                areaId: areaId,
                                matched: matched,
                                time: time)
            ranked.append(RankedHit(hit: hit,
                                    rank: allInTitle ? 0 : 1,
                                    foldedTitle: foldedTitle,
                                    isEvent: false,
                                    identity: task.meta.id.uuidString.lowercased(),
                                    secondaryIdentity: ""))
        }

        for event in candidateEvents {
            let foldedTitle = fold(event.title)
            guard words.allSatisfy({ foldedTitle.contains($0) }) else { continue }

            let areaId = eventAreaByCalendar[event.calendarId]
                .flatMap { visibleAreaIds.contains($0) ? $0 : nil }
            let hit = SearchHit(item: .event(ekEventId: event.ekEventId, isBlocker: event.isBlocker),
                                title: event.title,
                                areaId: areaId,
                                matched: [.title],
                                time: event.start)
            ranked.append(RankedHit(hit: hit,
                                    rank: 0,
                                    foldedTitle: foldedTitle,
                                    isEvent: true,
                                    identity: event.ekEventId,
                                    secondaryIdentity: event.calendarId))
        }

        ranked.sort { lhs, rhs in
            if lhs.rank != rhs.rank {
                return lhs.rank < rhs.rank
            }
            let lb = timeBucket(lhs.hit.time, now: now)
            let rb = timeBucket(rhs.hit.time, now: now)
            if lb != rb {
                return lb < rb
            }
            if let lt = lhs.hit.time, let rt = rhs.hit.time, lt != rt {
                return lb == 0 ? lt < rt : lt > rt
            }
            if lhs.foldedTitle != rhs.foldedTitle {
                return lhs.foldedTitle < rhs.foldedTitle
            }
            if lhs.isEvent != rhs.isEvent {
                return !lhs.isEvent
            }
            if lhs.identity != rhs.identity {
                return lhs.identity < rhs.identity
            }





            return lhs.secondaryIdentity < rhs.secondaryIdentity
        }

        let total = ranked.count
        let hits: [SearchHit]
        if let limit {
            hits = ranked.prefix(max(0, limit)).map(\.hit)
        } else {
            hits = ranked.map(\.hit)
        }
        return SearchResult(hits: hits, total: total)
    }

    private struct RankedHit {
        let hit: SearchHit
        let rank: Int
        let foldedTitle: String
        let isEvent: Bool
        let identity: String

        let secondaryIdentity: String
    }

    private static func timeBucket(_ time: Date?, now: Date) -> Int {
        guard let time else { return 2 }
        return time >= now ? 0 : 1
    }
}
