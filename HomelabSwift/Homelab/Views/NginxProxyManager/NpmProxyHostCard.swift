import SwiftUI

struct NpmProxyHostCard: View {
    let proxyHost: NpmProxyHost
    let npmColor: Color
    let t: Translations

    private var statusTone: StatusTone {
        if !proxyHost.isEnabled { return .unknown }
        return proxyHost.isOnline ? .ok : .error
    }

    private var statusLabel: String {
        if !proxyHost.isEnabled { return t.npmDisabled }
        return proxyHost.isOnline ? t.statusOnline : t.npmOffline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: AppTheme.tileSpacing) {
                Text(proxyHost.primaryDomain)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: AppTheme.tileSpacing)
                StatusMark(tone: statusTone, label: statusLabel)
            }

            if proxyHost.domainNames.count > 1 {
                Text(proxyHost.domainNames.dropFirst().joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)
                    .padding(.top, 4)
            }

            HStack(spacing: 6) {
                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .accessibilityHidden(true)
                Text(proxyHost.forwardTarget)
                    .font(.footnote.monospaced())
                    .foregroundStyle(AppTheme.text)
            }
            .padding(.top, 10)

            HStack(spacing: 6) {
                if proxyHost.hasSSL {
                    featureChip(icon: "lock.fill", text: "SSL")
                }
                if proxyHost.http2Support == 1 {
                    featureChip(icon: "bolt.fill", text: "HTTP/2")
                }
                if proxyHost.cachingEnabled == 1 {
                    featureChip(icon: "arrow.triangle.2.circlepath", text: t.npmCache)
                }
                if proxyHost.blockExploits == 1 {
                    featureChip(icon: "shield.fill", text: t.npmSecurity)
                }
            }
            .padding(.top, 8)
        }
        .padding(AppTheme.padding)
        .panelSurface()
    }

    private func featureChip(icon: String, text: String) -> some View {
        FeatureTag(icon: icon, label: text)
    }
}
