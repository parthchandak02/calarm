//
//  NoticeBanner.swift
//  Calarm
//

import SwiftUI

/// The card under the schedule header with an icon, two lines, one link and a close button:
/// the thanks after an update, and the prompt to get one.
struct NoticeBanner: View {
    @Environment(\.calarmTheme) private var theme

    let symbolName: String
    let title: String
    let detail: String
    let actionTitle: String
    let actionIdentifier: String
    let onAction: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbolName)
                .font(.subheadline)
                .foregroundStyle(theme.accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(CalarmFont.captionSemibold)
                    .foregroundStyle(theme.textPrimary)
                Text(detail)
                    .font(CalarmFont.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(2)
                Button(actionTitle, action: onAction)
                    .font(CalarmFont.captionSemibold)
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier(actionIdentifier)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, CalarmTheme.rowPaddingH)
        .padding(.vertical, 10)
        .background(theme.surfaceStroke.opacity(0.35))
        .accessibilityElement(children: .contain)
    }
}
