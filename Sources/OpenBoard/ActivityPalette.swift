import SwiftUI

/// The colors of Home's calendar, from a day with little done to a day with a lot.
enum ActivityPalette: String, CaseIterable, Identifiable {
    case blueYellow, green, purple, custom

    var id: Self { self }

    var title: String {
        switch self {
        case .blueYellow: "Blue → Yellow"
        case .green: "Green"
        case .purple: "Purple"
        case .custom: "Custom"
        }
    }

    static let defaultLow = "#1F2A7A"
    static let defaultHigh = "#FFD60A"

    /// One color for each of the four steps, as `#RRGGBB`. `low` and `high` are the person's own two.
    static func colors(_ palette: ActivityPalette, low: String, high: String) -> [String] {
        switch palette {
        case .blueYellow: [defaultLow, "#2F5BFF", "#E8264A", defaultHigh]
        case .green: ["#0E4429", "#006D32", "#26A641", "#39D353"]
        case .purple: ["#2D2160", "#5B3FB5", "#8B6CF0", "#C9B6FF"]
        case .custom: blend(from: rgb(low) ?? rgb(defaultLow)!, to: rgb(high) ?? rgb(defaultHigh)!)
        }
    }

    /// The two ends and the two colors evenly between them.
    private static func blend(from low: [Double], to high: [Double]) -> [String] {
        (0..<4).map { step in
            let parts = zip(low, high).map { Int(($0 + ($1 - $0) * Double(step) / 3).rounded()) }
            return String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
        }
    }

    /// Red, green, and blue, 0 to 255.
    static func rgb(_ hex: String) -> [Double]? {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        return [16, 8, 0].map { Double((value >> $0) & 0xFF) }
    }
}
