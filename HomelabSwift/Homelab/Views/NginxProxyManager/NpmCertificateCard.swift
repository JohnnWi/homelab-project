import SwiftUI

struct NpmCertificateCard: View {
    let certificate: NpmCertificate
    let npmColor: Color
    let t: Translations
    let inUse: Bool
    var onRenew: (() -> Void)?
    var onDelete: (() -> Void)?

    private var expiryColor: Color {
        certificate.isExpired ? AppTheme.danger : AppTheme.running
    }

    private var providerLabel: String {
        certificate.isLetsEncrypt ? t.npmLetsencrypt : t.npmCustomCert
    }

    private var formattedExpiry: String? {
        guard let expiresOn = certificate.expiresOn else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = formatter.date(from: expiresOn)
        if date == nil {
            formatter.formatOptions = [.withInternetDateTime]
            date = formatter.date(from: expiresOn)
        }
        guard let parsed = date else { return nil }
        let display = DateFormatter()
        display.dateStyle = .medium
        display.timeStyle = .none
        return display.string(from: parsed)
    }

    var body: some View {
        HomelabPanel {
            PanelRow(title: certificate.niceName.isEmpty ? certificate.primaryDomain : certificate.niceName, detail: providerLabel) {
                IconTile(icon: "lock.shield", tint: npmColor)
            } trailing: {
                if inUse {
                    StatusMark(tone: .ok, label: t.npmInUse)
                }
            }

            if !certificate.domainNames.isEmpty {
                Text(certificate.domainNames.joined(separator: ", "))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(2)
            }

            HStack(spacing: AppTheme.tileSpacing) {
                if certificate.isExpired {
                    ToneBadge(tone: .error, label: t.npmExpired)
                } else if let expiry = formattedExpiry {
                    Text(String(format: t.npmExpires, expiry))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(AppTheme.text)
                }
                Spacer()
                if certificate.isLetsEncrypt, let onRenew {
                    Button(action: onRenew) {
                        Label(t.npmRenew, systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: AppTheme.minTarget)
                    }
                    .buttonStyle(.borderless)
                    .tint(AppTheme.accent)
                }
                if let onDelete {
                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                            .font(.body)
                            .foregroundStyle(AppTheme.danger)
                            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.delete)
                }
            }
        }
    }
}
