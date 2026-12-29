import SwiftUI

/// Shown above the last known content when the instance stops answering.
struct OfflineBanner: View {
    let serviceName: String
    let onReconnect: () -> Void
    @Environment(Localizer.self) private var localizer

    var body: some View {
        Notice(tone: .error, text: String(format: localizer.t.offlineUnreachable, serviceName)) {
            Button(localizer.t.reconnect, action: onReconnect)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.accent)
                .buttonStyle(.plain)
                .frame(minHeight: AppTheme.minTarget)
        }
        .padding(.horizontal, AppTheme.padding)
        .padding(.top, 8)
    }
}
