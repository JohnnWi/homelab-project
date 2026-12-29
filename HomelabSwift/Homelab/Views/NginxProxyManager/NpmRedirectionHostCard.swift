import SwiftUI

struct NpmRedirectionHostCard: View {
    let host: NpmRedirectionHost
    let npmColor: Color
    let t: Translations

    private var statusTone: StatusTone {
        host.isEnabled ? .ok : .unknown
    }

    private var statusLabel: String {
        host.isEnabled ? t.npmEnabled : t.npmDisabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: AppTheme.tileSpacing) {
                Text(host.primaryDomain)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: AppTheme.tileSpacing)
                StatusMark(tone: statusTone, label: statusLabel)
            }

            if host.domainNames.count > 1 {
                Text(host.domainNames.dropFirst().joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)
                    .padding(.top, 4)
            }

            HStack(spacing: 6) {
                Image(systemName: "arrow.right")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)

                Text("\(host.forwardHttpCode)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.text)

                Image(systemName: "arrow.right")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)

                Text("\(host.forwardScheme)://\(host.forwardDomainName)")
                    .font(.footnote.monospaced())
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
            }
            .padding(.top, 10)

            HStack(spacing: 6) {
                if host.hasSSL {
                    featureChip(icon: "lock.fill", text: "SSL")
                }
                if host.http2Support == 1 {
                    featureChip(icon: "bolt.fill", text: "HTTP/2")
                }
                if host.blockExploits == 1 {
                    featureChip(icon: "shield.fill", text: t.npmSecurity)
                }
                if host.preservePath == 1 {
                    featureChip(icon: "arrow.turn.down.right", text: t.npmPreservePath)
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
