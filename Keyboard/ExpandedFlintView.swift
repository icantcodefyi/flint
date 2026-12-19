import FlintKit
import SwiftUI

/// Expanded Flint keyboard canvas: top bar (`Keys` · real status line · `Cancel`/`Stop`)
/// plus `FlintCanvas` with strike hairline hand-off and live-mirror Reply signaling.
/// No inline text field or mini keyboard (Shared Decision 1).
struct ExpandedFlintView: View {
    @Bindable var model: KeyboardChromeModel
    let onBackToKeys: () -> Void
    let onCancel: () -> Void
    let onSend: (FlintOutgoing, Bool) -> Void

    var body: some View {
        let insertOnly = !model.isLiveMirrorActive
        let reply = LiveMirrorController.normalizeReply(model.session.replyText)
        VStack(spacing: 0) {
            topHeader
            Divider().opacity(0.45)

            FlintCanvas(session: model.session, onSend: { onSend($0, insertOnly) })
                .flintReplyPendingLink(!insertOnly && LiveMirrorController.humanText(reply) != reply)
                .flintStrikeProgress(model.canvasStrikeProgress)
                .flintReplyMirroredLive(model.isLiveMirrorActive)
                .flintHideStatusLine(true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(model.isDark ? Color(uiColor: .secondarySystemGroupedBackground).opacity(0.25) : Color.clear)
        .environment(\.colorScheme, model.isDark ? .dark : .light)
    }

    private var topHeader: some View {
        HStack(spacing: 8) {
            Button(action: onBackToKeys) {
                HStack(spacing: 4) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 13, weight: .medium))
                    Text("Keys")
                        .font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(FlintTheme.labelPrimary)
                .frame(minWidth: 58, minHeight: 42, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SparkChipPressStyle())
            .accessibilityLabel("Back to keys")

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                KeyboardSparkIcon(height: 11.5, color: Brand.spark)

                Text(model.topBarStatusLine)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(model.session.isStreaming ? FlintTheme.labelSecondary : FlintTheme.labelPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.18), value: model.topBarStatusLine)
            }
            .frame(maxWidth: 210)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 4)

            Button(action: onCancel) {
                Text(model.session.isStreaming ? "Stop" : "Cancel")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(FlintTheme.labelSecondary)
                    .frame(minWidth: 52, minHeight: 42, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SparkChipPressStyle())
            .accessibilityLabel(model.session.isStreaming ? "Stop generating" : (!model.isLiveMirrorActive ? "Cancel" : "Cancel and restore draft"))
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
    }
}
