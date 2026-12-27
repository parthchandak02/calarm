//
//  CalarmAccent.swift
//  CalarmShared
//

import SwiftUI

enum CalarmAccent: String, CaseIterable, Identifiable, Codable, Sendable {
    case amber
    case orange
    case coral
    case rose
    case violet
    case sky
    case mint
    case lime

    var id: String { rawValue }

    var title: String {
        switch self {
        case .orange: "Orange"
        case .amber: "Amber"
        case .coral: "Coral"
        case .rose: "Rose"
        case .violet: "Violet"
        case .sky: "Sky"
        case .mint: "Mint"
        case .lime: "Lime"
        }
    }

    var color: Color {
        switch self {
        case .orange: Color(red: 1.0, green: 0.58, blue: 0.0)
        case .amber: Color(red: 1.0, green: 0.69, blue: 0.0)
        case .coral: Color(red: 1.0, green: 0.45, blue: 0.42)
        case .rose: Color(red: 1.0, green: 0.38, blue: 0.55)
        case .violet: Color(red: 0.62, green: 0.45, blue: 1.0)
        case .sky: Color(red: 0.35, green: 0.72, blue: 1.0)
        case .mint: Color(red: 0.35, green: 0.88, blue: 0.75)
        case .lime: Color(red: 0.72, green: 0.92, blue: 0.35)
        }
    }

    /// `color` is for dark surfaces, the widget and the Island. On the light board it was close to
    /// unreadable (amber 1.7:1), so there each accent is the same hue, dark enough for small text.
    func color(isDark: Bool) -> Color {
        isDark ? color : Color(red: onLight.red, green: onLight.green, blue: onLight.blue)
    }

    var onLight: (red: Double, green: Double, blue: Double) {
        let hex: Int = switch self {
        case .amber: 0x835C00
        case .orange: 0x994C00
        case .coral: 0xB03824
        case .rose: 0xBB1758
        case .violet: 0x6D3FE0
        case .sky: 0x0965A8
        case .mint: 0x0E705C
        case .lime: 0x4B6D00
        }
        return (Double(hex >> 16) / 255, Double(hex >> 8 & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    static func resolved(from rawValue: String?) -> CalarmAccent {
        guard let rawValue, let accent = CalarmAccent(rawValue: rawValue) else {
            return .amber
        }
        return accent
    }
}
