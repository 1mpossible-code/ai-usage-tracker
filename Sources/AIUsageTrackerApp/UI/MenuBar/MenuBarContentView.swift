import SwiftUI

struct MenuBarContentView: View {
    @ObservedObject var appState: AppState
    let openSettings: () -> Void
    let quitApplication: () -> Void

    private enum RefreshFeedback: Equatable {
        case idle
        case success
    }

    @State private var refreshRotation: Double = 0
    @State private var refreshFeedback: RefreshFeedback = .idle

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(appState.providerSnapshots) { snapshot in
                providerSection(snapshot: snapshot)
            }

            Divider()
                .padding(.vertical, 4)

            HStack(spacing: 12) {
                Button {
                    withAnimation(.linear(duration: 0.5)) {
                        refreshRotation += 360
                    }
                    refreshFeedback = .idle
                    Task {
                        await appState.refresh(trigger: .manual)
                        refreshFeedback = .success
                        try? await Task.sleep(for: .seconds(1.1))
                        if refreshFeedback == .success {
                            refreshFeedback = .idle
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Group {
                            if appState.refreshCoordinator.isRefreshing {
                                ProgressView()
                                    .controlSize(.small)
                            } else if refreshFeedback == .success {
                                Image(systemName: "checkmark")
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .rotationEffect(.degrees(refreshRotation))
                            }
                        }
                        Text(refreshButtonTitle)
                    }
                }
                .disabled(appState.refreshCoordinator.isRefreshing)

                Spacer()

                if appState.refreshCoordinator.isRefreshing {
                    Text("Refreshing…")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else if let updatedLabel = updatedLabel {
                    Text(updatedLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .keyboardShortcut(",")

                Button {
                    quitApplication()
                } label: {
                    Image(systemName: "xmark.circle")
                }
            }
            .buttonStyle(.borderless)
            .font(.caption)
        }
        .padding(16)
        .frame(minWidth: 280, maxWidth: 320)
        .onAppear {
            appState.isPopoverPresented = true
        }
        .onDisappear {
            appState.isPopoverPresented = false
        }
    }

    @ViewBuilder
    private func providerSection(snapshot: UsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: iconName(for: snapshot.provider))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(snapshot.provider.displayName)
                    .font(.subheadline.weight(.semibold))

                Spacer()

                statusBadge(for: snapshot)
            }

            if (snapshot.status == .available || snapshot.status == .refreshing) && !snapshot.metrics.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(snapshot.metrics) { metric in
                        metricRow(snapshot: snapshot, metric: metric)
                    }
                }
                .padding(.leading, 20)
            } else if snapshot.status == .requiresAuthentication {
                HStack {
                    Text("Sign in required")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                .padding(.leading, 20)
            } else if snapshot.status == .error {
                HStack {
                    Text("Error loading data")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                .padding(.leading, 20)
            } else if snapshot.status == .refreshing {
                HStack {
                    ProgressView()
                        .scaleEffect(0.6)
                    Text("Loading…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 20)
            }
        }
        .padding(10)
        .background(cardBackground(for: snapshot), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func metricRow(snapshot: UsageSnapshot, metric: UsageMetric) -> some View {
        HStack(spacing: 0) {
            Text(metric.title.replacingOccurrences(of: " quota", with: "", options: .caseInsensitive))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 70, alignment: .leading)

            Spacer(minLength: 8)

            if let copilotCount = copilotCountLabel(snapshot: snapshot, metric: metric) {
                Text(copilotCount)
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(.primary)
                    .frame(width: 58, alignment: .trailing)
            } else if let remaining = metric.remainingPercent {
                Text("\(Int(remaining.rounded()))%")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(colorForPercent(remaining))
                    .frame(width: 36, alignment: .trailing)
            }

            if let resetAt = metric.resetAt {
                Text("·")
                    .font(.caption)
                    .foregroundStyle(.quaternary)
                    .padding(.horizontal, 6)

                Text(timeUntilReset(resetAt))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func statusBadge(for snapshot: UsageSnapshot) -> some View {
        switch snapshot.status {
        case .idle, .available:
            EmptyView()
        case .refreshing:
            ProgressView()
                .scaleEffect(0.5)
        case .unavailable:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption2)
                .foregroundStyle(.orange)
        case .requiresAuthentication:
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.caption2)
                .foregroundStyle(.orange)
        case .error:
            Image(systemName: "xmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(.red)
        }
    }

    private var refreshButtonTitle: String {
        if appState.refreshCoordinator.isRefreshing {
            return "Refreshing…"
        }
        if refreshFeedback == .success {
            return "Refreshed"
        }
        return "Refresh"
    }

    private var updatedLabel: String? {
        guard let date = appState.usageStore.lastRefreshDate else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return "Updated \(formatter.localizedString(for: date, relativeTo: Date()))"
    }

    private func colorForPercent(_ percent: Double) -> Color {
        switch percent {
        case ..<15:
            return .red
        case ..<30:
            return .orange
        case ..<50:
            return .yellow
        default:
            return .green
        }
    }

    private func timeUntilReset(_ date: Date) -> String {
        let now = Date()
        let diff = date.timeIntervalSince(now)
        guard diff > 0 else { return "now" }

        let hours = Int(diff) / 3600
        let minutes = (Int(diff) % 3600) / 60

        if hours >= 24 {
            let days = hours / 24
            let remainingHours = hours % 24
            if remainingHours > 0 {
                return "\(days)d \(remainingHours)h"
            }
            return "\(days)d"
        } else if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }

    private func copilotCountLabel(snapshot: UsageSnapshot, metric: UsageMetric) -> String? {
        guard snapshot.provider == .copilot else { return nil }
        guard metric.id == "premium-interactions" || metric.title.lowercased().contains("premium") else { return nil }
        guard let detail = metric.detailText else { return nil }

        let pattern = #"(\d+)\s+of\s+(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(detail.startIndex..., in: detail)
        guard let match = regex.firstMatch(in: detail, range: range),
              let firstRange = Range(match.range(at: 1), in: detail),
              let secondRange = Range(match.range(at: 2), in: detail) else {
            return nil
        }

        return "\(detail[firstRange])/\(detail[secondRange])"
    }

    private func iconName(for provider: ProviderID) -> String {
        switch provider {
        case .codex:
            return "terminal"
        case .copilot:
            return "chevron.left.forwardslash.chevron.right"
        case .cursor:
            return "cursorarrow.rays"
        }
    }

    private func cardBackground(for snapshot: UsageSnapshot) -> Color {
        Color.secondary.opacity(0.06)
    }
}
