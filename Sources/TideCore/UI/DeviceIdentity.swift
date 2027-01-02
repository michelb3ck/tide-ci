import Foundation













public enum DeviceIdentity {

    public static let key = "device.id"










    public static func stored(in defaults: ShellDefaults, make: () -> String) -> String {
        if let kept = defaults.string(forKey: key),
           !kept.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return kept
        }
        let fresh = make()
        defaults.set(fresh, forKey: key)
        return fresh
    }
}
