import SwiftUI

struct NpmAccessListCard: View {
    let accessList: NpmAccessList
    let t: Translations
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(accessList.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)

                Spacer()

                Spacer(minLength: 0)
            }

            let usersCount = accessList.items?.count ?? 0
            let clientsCount = accessList.clients?.count ?? 0
            Text("\(usersCount) \(t.npmAccessListUsers) • \(clientsCount) \(t.npmAccessListRules)")
                .font(.caption2)
                .foregroundStyle(AppTheme.textMuted)
        }
        .padding(AppTheme.padding)
        .panelSurface()
        .contentShape(Rectangle())
        .onTapGesture { onEdit() }
    }
}
