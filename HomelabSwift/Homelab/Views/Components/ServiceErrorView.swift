import SwiftUI

/// Failed or offline screen, with the message of the server and a way to try again.
public struct ServiceErrorView: View {
    public let error: APIError
    public let retryAction: () async -> Void
    /// The instance does not answer: same layout, neutral colours.
    let isOffline: Bool

    public init(error: APIError, retryAction: @escaping () async -> Void) {
        self.init(error: error, isOffline: false, retryAction: retryAction)
    }

    init(error: APIError, isOffline: Bool, retryAction: @escaping () async -> Void) {
        self.error = error
        self.isOffline = isOffline
        self.retryAction = retryAction
    }

    @Environment(Localizer.self) private var localizer
    @State private var isRetrying = false

    public var body: some View {
        StateMessage(
            icon: iconName,
            title: title,
            message: error.localizedDescription,
            tone: isOffline ? nil : .error
        ) {
            Button {
                Task {
                    isRetrying = true
                    await retryAction()
                    isRetrying = false
                }
            } label: {
                HStack(spacing: 8) {
                    if isRetrying {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .accessibilityHidden(true)
                    }
                    Text(localizer.t.retry)
                }
                .frame(minWidth: 120)
            }
            .buttonStyle(.filled)
            .disabled(isRetrying)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Computed Properties

    private var iconName: String {
        if isOffline { return "wifi.slash" }
        switch error {
        case .notConfigured: return "gearshape.fill"
        case .invalidURL: return "link.badge.plus"
        case .unauthorized: return "lock.slash.fill"
        case .bothURLsFailed: return "network.slash"
        default: return "exclamationmark.triangle.fill"
        }
    }

    private var title: String {
        switch error {
        case .notConfigured: return localizer.t.launcherNotConfigured
        case .unauthorized: return localizer.t.loginErrorCredentials
        case .bothURLsFailed: return localizer.t.loginErrorFailed
        default: return localizer.t.error
        }
    }
}

/// A screen reached from a dashboard that could not load its data.
struct RetryMessage: View {
    @Environment(Localizer.self) private var localizer
    let message: String
    let retry: () async -> Void

    var body: some View {
        StateMessage(
            icon: "exclamationmark.triangle",
            title: localizer.t.error,
            message: message,
            tone: .error
        ) {
            Button(localizer.t.retry) {
                Task { await retry() }
            }
            .buttonStyle(.filled)
        }
        .frame(maxHeight: .infinity)
    }
}
