import Foundation






public struct TideColor: Hashable, Sendable {

    public let red: Int
    public let green: Int
    public let blue: Int

    public init(red: Int, green: Int, blue: Int) {
        self.red = Self.clamp(red, to: 0...255)
        self.green = Self.clamp(green, to: 0...255)
        self.blue = Self.clamp(blue, to: 0...255)
    }


    public init?(hex: String) {
        let body = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        var value = 0
        var count = 0
        for byte in body.utf8 {
            guard count < 6 else { return nil }
            let digit: Int
            switch byte {
            case 48...57:  digit = Int(byte - 48)
            case 65...70:  digit = Int(byte - 65 + 10)
            case 97...102: digit = Int(byte - 97 + 10)
            default: return nil
            }
            value = (value << 4) | digit
            count += 1
        }
        guard count == 6 else { return nil }
        self.red = (value >> 16) & 0xFF
        self.green = (value >> 8) & 0xFF
        self.blue = value & 0xFF
    }


    public var hex: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }


    public var luminance: Double {
        0.2126 * Self.linearChannel(red)
            + 0.7152 * Self.linearChannel(green)
            + 0.0722 * Self.linearChannel(blue)
    }


    public func contrast(with other: TideColor) -> Double {
        let l1 = luminance
        let l2 = other.luminance
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }



    public func blended(towards other: TideColor, percent: Int) -> TideColor {
        let p = Double(Self.clamp(percent, to: 0...100))
        func step(_ own: Int, _ target: Int) -> Int {
            Int((Double(own) + Double(target - own) * p / 100.0).rounded())
        }
        return TideColor(
            red: step(red, other.red),
            green: step(green, other.green),
            blue: step(blue, other.blue)
        )
    }

    private static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    private static func linearChannel(_ value: Int) -> Double {
        let c = Double(value) / 255.0
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    public static let white = TideColor(red: 255, green: 255, blue: 255)
    public static let black = TideColor(red: 0, green: 0, blue: 0)
}









public enum AreaColors {

    public static let textRatio = 4.5

    public static let graphicRatio = 3.0








    public static let lightPage = TideColor(red: 242, green: 242, blue: 247)








    public static let darkPage = TideColor(red: 28, green: 28, blue: 30)



    public static func text(on fill: TideColor) -> TideColor {
        fill.contrast(with: .white) >= fill.contrast(with: .black) ? .white : .black
    }







    public static func tint(_ colour: TideColor, on page: TideColor, minRatio: Double) -> TideColor {
        if colour.contrast(with: page) >= minRatio {
            return colour
        }
        let target: TideColor = page.luminance > 0.5 ? .black : .white
        for percent in 1...100 {
            let candidate = colour.blended(towards: target, percent: percent)
            if candidate.contrast(with: page) >= minRatio {
                return candidate
            }
        }
        return target
    }
}
