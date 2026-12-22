//
//  NoticeBanner.swift
//  Calarm
//

import SwiftUI

/// The card under the schedule header with an icon, two lines, one link and a close button:
/// the thanks after an update, and the prompt to get one.
struct NoticeBanner: View {
    @Environment(\.calarmTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                Button(action: onAction) {
                    Text(actionTitle)
                        .font(CalarmFont.captionSemibold)
                        .foregroundStyle(theme.accent)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: CalarmTheme.bellTapSize, alignment: .top)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // One short line leaves spare height in the 44 pt tap area; wrapped large text does not.
                .padding(.bottom, dynamicTypeSize.isAccessibilitySize ? 0 : -20)
                    .accessibilityIdentifier(actionIdentifier)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: CalarmTheme.bellTapSize, height: CalarmTheme.bellTapSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(-8)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, CalarmTheme.rowPaddingH)
        .padding(.vertical, 10)
        .background(theme.surfaceStroke.opacity(0.35))
        .accessibilityElement(children: .contain)
    }
}
