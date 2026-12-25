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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(report.status)
                .font(CalarmFont.boardDetail)
                .foregroundStyle(theme.accent)
                .padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings.alarms.smartArmingStatus")

            // Closed until asked for: the schedule already shows each decision on its event.
            ForEach(showsAll ? report.items : []) { item in
                BoardLine(title: item.title, detail: item.detail) {
                    ArmSquare(isOn: item.armed).accessibilityHidden(true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.spoken)
            }

            if !report.items.isEmpty {
                BoardButton(title: showsAll ? "Hide decisions" : "Show decisions") { showsAll.toggle() }
                    .padding(.top, 10)
            }
        }
    }
}
