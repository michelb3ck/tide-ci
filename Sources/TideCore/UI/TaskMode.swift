import Foundation












public enum TaskMode: String, CaseIterable, Hashable, Sendable {
    case list, week



    public static let `default` = TaskMode.list



    public static let key = "tasks.mode"


    public var title: String {
        switch self {
        case .list: return "Liste"
        case .week: return "Woche"
        }
    }






    public static func stored(in defaults: ShellDefaults) -> TaskMode {
        guard let raw = defaults.string(forKey: key), let value = TaskMode(rawValue: raw) else {
            return .default
        }
        return value
    }



    public func store(in defaults: ShellDefaults) {
        defaults.set(rawValue, forKey: Self.key)
    }
}
