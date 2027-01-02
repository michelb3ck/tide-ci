import Foundation


public enum ShellTab: String, Codable, CaseIterable, Hashable, Sendable {
    case calendar, tasks, add, knowledge, more
}

extension ShellTab {

    public var title: String {
        switch self {
        case .calendar: "Kalender"
        case .tasks: "Aufgaben"
        case .add: ""
        case .knowledge: "Wissen"
        case .more: "Mehr"
        }
    }


    public var symbolName: String {
        switch self {
        case .calendar: "calendar"
        case .tasks: "checklist"
        case .add: "plus.circle.fill"
        case .knowledge: "book"
        case .more: "ellipsis.circle"
        }
    }


    public var accessibilityLabel: String {
        switch self {
        case .calendar: "Kalender"
        case .tasks: "Aufgaben"
        case .add: "Neues anlegen"
        case .knowledge: "Wissen"
        case .more: "Mehr"
        }
    }


    public var isAction: Bool {
        self == .add
    }



    public var emptyText: String? {
        switch self {
        case .calendar: "Hier erscheint dein Kalender."
        case .tasks: "Hier erscheinen deine Aufgaben."
        case .add: nil
        case .knowledge: "Hier erscheint dein Wissen."
        case .more: nil
        }
    }
}


public enum Appearance: String, Codable, CaseIterable, Hashable, Sendable {
    case system, light, dark


    public static let `default` = Appearance.system


    public static func stored(in defaults: ShellDefaults) -> Appearance {
        guard let raw = defaults.string(forKey: ShellState.appearanceKey),
              let value = Appearance(rawValue: raw) else {
            return .default
        }
        return value
    }
}


public protocol ShellDefaults: AnyObject {

    func string(forKey key: String) -> String?

    func set(_ value: String?, forKey key: String)
}


public struct ShellState: Hashable, Sendable {

    public static let appearanceKey = "shell.appearance"


    public static let startTab = ShellTab.calendar


    public private(set) var selected: ShellTab


    public private(set) var appearance: Appearance


    public private(set) var isAddSheetOpen: Bool













    public private(set) var savedSentence: TideTask?


    public var savedSentenceTaskId: UUID? { savedSentence?.meta.id }






















































    public func bannerTask(in tasks: [TideTask]) -> TideTask? {
        guard let saved = savedSentence else { return nil }
        guard let live = tasks.first(where: { $0.meta.id == saved.meta.id }) else { return nil }
        return Self.asTheUserHasIt(live) == Self.asTheUserHasIt(saved) ? live : nil
    }




    private static func asTheUserHasIt(_ task: TideTask) -> TideTask {
        var out = task
        out.meta.version = 0
        out.meta.updatedBy = .server
        out.meta.updatedAt = Date(timeIntervalSince1970: 0)
        if out.status == .planned { out.status = .open }
        return out
    }






















    public mutating func savedSentenceChecked(in tasks: [TideTask]) {
        guard let saved = savedSentence else { return }
        guard let live = tasks.first(where: { $0.meta.id == saved.meta.id }) else {
            savedSentence = nil
            return
        }
        savedSentence = Self.asTheUserHasIt(live) == Self.asTheUserHasIt(saved) ? live : nil
    }


    public init(defaults: ShellDefaults) {
        self.selected = Self.startTab
        self.appearance = Appearance.stored(in: defaults)
        self.isAddSheetOpen = false
    }


    public mutating func select(_ tab: ShellTab) {
        if tab.isAction {
            isAddSheetOpen = true
        } else {
            selected = tab
        }
    }




    public mutating func closeAddSheet() {
        isAddSheetOpen = false
    }




    public mutating func sentenceSaved(_ task: TideTask) {
        savedSentence = task
    }


    public mutating func sentenceUndone() {
        savedSentence = nil
    }


    public mutating func savedSentenceOpened() {
        savedSentence = nil
    }


    public mutating func setAppearance(_ appearance: Appearance, in defaults: ShellDefaults) {
        self.appearance = appearance
        defaults.set(appearance.rawValue, forKey: Self.appearanceKey)
    }
}
