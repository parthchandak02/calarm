import XCTest
@testable import Calarm

@MainActor
final class CalarmAccentTests: XCTestCase {
    private typealias RGB = (red: Double, green: Double, blue: Double)

    private func luminance(_ color: RGB) -> Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    private func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (dark, light) = (min(luminance(a), luminance(b)), max(luminance(a), luminance(b)))
        return (light + 0.05) / (dark + 0.05)
    }

    /// WCAG AA for small text, on the light board and on its darker surface (`CalarmTheme`).
    func testEveryAccentIsReadableOnTheLightBoard() {
        let background: RGB = (0.97, 0.97, 0.98)
        let surface: RGB = (0.97 * 0.95, 0.97 * 0.95, 0.98 * 0.95)
        for accent in CalarmAccent.allCases {
            for ground in [background, surface] {
                XCTAssertGreaterThanOrEqual(contrast(accent.onLight, ground), 4.5, accent.rawValue)
            }
        }
    }
}
