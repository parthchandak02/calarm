//
//  SmartArmingViews.swift
//  Calarm
//

import SwiftUI

/// The user's own rules for the model, in their words. The placeholder is the whole manual.
struct SmartArmingRulesView: View {
    @Environment(\.calarmTheme) private var theme
    @State private var draft = ""
    @FocusState private var isTyping: Bool

    let rules: [String]
    let onAdd: (String) -> Void
    let onRemove: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rules, id: \.self) { rule in
                HStack(spacing: 12) {
                    Text(rule)
                        .font(CalarmFont.boardTitle)
                        .foregroundStyle(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        onRemove(rule)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: CalarmTheme.minimumTouchTarget, height: CalarmTheme.minimumTouchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove rule: \(rule)")
                }
                .modifier(RuleRow())
            }

            if rules.count < SmartArming.ruleLimit {
                HStack(spacing: 12) {
                    TextField(
                        "Add a rule",
                        text: $draft,
                        prompt: Text(rules.isEmpty ? "Add a rule: never ring for lunch" : "Add a rule").foregroundStyle(theme.textSecondary)
                    )
                    .font(CalarmFont.boardTitle)
                    .foregroundStyle(theme.textPrimary)
                    .tint(theme.accent)
                    .submitLabel(.done)
                    .focused($isTyping)
                    .onSubmit(add)
                    .accessibilityIdentifier("settings.alarms.smartArmingRule")

                    if !draft.isEmpty {
                        Button("ADD", action: add)
                            .font(CalarmFont.boardLabel)
                            .foregroundStyle(theme.accent)
                            .buttonStyle(.plain)
                            .frame(minWidth: CalarmTheme.minimumTouchTarget, minHeight: CalarmTheme.minimumTouchTarget)
                    }
                }
                .modifier(RuleRow())
                .contentShape(Rectangle())
                .onTapGesture { isTyping = true }
            }
        }
        .padding(.top, 6)
    }

    private func add() {
        onAdd(draft)
        draft = ""
    }

    private struct RuleRow: ViewModifier {
        @Environment(\.calarmTheme) private var theme

        func body(content: Content) -> some View {
            content
                .frame(minHeight: CalarmTheme.minimumTouchTarget)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(theme.surfaceStroke.opacity(0.6)).frame(height: 1)
                }
        }
    }
}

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
