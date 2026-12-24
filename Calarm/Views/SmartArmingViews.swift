//
//  SmartArmingViews.swift
//  Calarm
//

import SwiftUI

/// Settings → Alarms, under the Smart arming switch: what it did, or why it did nothing.
struct SmartArmingReportView: View {
    @Environment(\.calarmTheme) private var theme
    @State private var showsAll = false

    let report: SmartArmingReport

    private var shown: [SmartArmingReport.Item] {
        showsAll ? report.items : Array(report.items.prefix(SmartArmingReport.collapsedItemCount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(report.status)
                .font(CalarmFont.boardDetail)
                .foregroundStyle(theme.accent)
                .padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings.alarms.smartArmingStatus")

            ForEach(shown) { item in
                BoardLine(title: item.title, detail: item.detail) {
                    ArmSquare(isOn: item.armed).accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }

            if report.items.count > shown.count {
                BoardButton(title: "Show all \(report.items.count)") { showsAll = true }
                    .padding(.top, 10)
            }
        }
    }
}
