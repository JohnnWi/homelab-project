import SwiftUI

struct NpmStreamCard: View {
    let stream: NpmStream
    let npmColor: Color
    let t: Translations

    private var statusTone: StatusTone {
        if !stream.isEnabled { return .unknown }
        return stream.isOnline ? .ok : .error
    }

    private var statusLabel: String {
        if !stream.isEnabled { return t.npmDisabled }
        return stream.isOnline ? t.statusOnline : t.npmOffline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: AppTheme.tileSpacing) {
                Text(":\(stream.incomingPort)")
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: AppTheme.tileSpacing)
                StatusMark(tone: statusTone, label: statusLabel)
            }

            HStack(spacing: 6) {
                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
                Text("\(stream.forwardingHost):\(stream.forwardingPort)")
                    .font(.footnote.monospaced())
                    .foregroundStyle(AppTheme.text)
            }
            .padding(.top, 10)

            HStack(spacing: 6) {
                if stream.tcpForwarding == 1 {
                    protocolChip(text: "TCP")
                }
                if stream.udpForwarding == 1 {
                    protocolChip(text: "UDP")
                }
            }
            .padding(.top, 8)
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private func protocolChip(text: String) -> some View {
        Tag(text, color: npmColor)
    }
}
