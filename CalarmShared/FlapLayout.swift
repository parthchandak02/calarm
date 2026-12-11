//
//  FlapLayout.swift
//  CalarmShared
//
//  Which flap tiles `FlapTimer` draws for a given time left. Kept free of SwiftUI so it is
//  tested on macOS.
//

import Foundation

nonisolated enum FlapLayout {
    enum Cell: Equatable {
        case digit
        case colon
    }

    struct Group: Equatable {
        let digits: Int
        let unit: String
    }

    /// Groups for the timer string `Text(timerInterval:, showsHours: remaining >= 3600)` shows
    /// when `remaining` is left.
    static func groups(remaining: TimeInterval) -> [Group] {
        let seconds = max(0, Int(remaining))
        if seconds >= 3_600 {
            return [
                Group(digits: String(seconds / 3_600).count, unit: "HRS"),
                Group(digits: 2, unit: "MIN"),
                Group(digits: 2, unit: "SEC"),
            ]
        }
        return [Group(digits: String(seconds / 60).count, unit: "MIN"), Group(digits: 2, unit: "SEC")]
    }

    static func cells(for groups: [Group]) -> [Cell] {
        groups.enumerated().flatMap { index, group in
            (index > 0 ? [Cell.colon] : []) + Array(repeating: Cell.digit, count: group.digits)
        }
    }
}
