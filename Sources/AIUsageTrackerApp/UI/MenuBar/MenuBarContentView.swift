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
                        .frame(minWidth: 24, minHeight: 24)
                        .contentShape(Rectangle())
                }
                .help("Settings")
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

            let presentation = UsageSnapshotPresentation(snapshot: snapshot, settings: appState.settings)
            if (snapshot.status == .available || snapshot.status == .refreshing) && !snapshot.metrics.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    summaryHeader(for: presentation)

                    ForEach(snapshot.metrics) { metric in
                        metricRow(snapshot: snapshot, metric: metric)
                    }
                }
                .padding(.leading, 20)
            } else if snapshot.status == .requiresAuthentication {
                summaryHeader(for: presentation)
                    .padding(.leading, 20)
            } else if snapshot.status == .error || snapshot.status == .unavailable || snapshot.status == .idle {
                summaryHeader(for: presentation)
                    .padding(.leading, 20)
            } else if snapshot.status == .refreshing {
                summaryHeader(for: presentation)
                    .padding(.leading, 20)
            }
        }
        .padding(10)
        .background(cardBackground(for: snapshot), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func metricRow(snapshot: UsageSnapshot, metric: UsageMetric) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(shortMetricTitle(for: metric))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .layoutPriority(1)

            let selection = UsageSnapshotSummaryFormatter.summarySelection(for: snapshot, settings: appState.settings)
            let presentation = UsageSnapshotSummaryFormatter.metricRowPresentation(
                for: snapshot,
                metric: metric,
                selection: selection
            )

            Spacer(minLength: 0)

            if let valueText = presentation.valueText {
                Text(valueText)
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(color(for: presentation.tint))
                    .frame(width: valueText.count > 4 ? 58 : 36, alignment: .trailing)
            }

            if let resetAt = metric.resetAt {
                Text("·")
                    .font(.caption)
                    .foregroundStyle(.quaternary)

                Text(timeUntilReset(resetAt))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func shortMetricTitle(for metric: UsageMetric) -> String {
        switch metric.id {
        case "premium-interactions":
            return "Premium"
        case "cursor-auto":
            return "Auto"
        case "cursor-api":
            return "API"
        default:
            return metric.title.replacingOccurrences(of: " quota", with: "", options: .caseInsensitive)
        }
    }

    @ViewBuilder
    private func summaryHeader(for presentation: UsageSnapshotPresentation) -> some View {
        let summary = presentation.summaryLine()
        VStack(alignment: .leading, spacing: 2) {
            Text(summary.title)
                .font(.caption)
                .foregroundStyle(presentation.statusColor())
                .fixedSize(horizontal: false, vertical: true)

            if let subtitle = summary.subtitle,
               !subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func statusBadge(for snapshot: UsageSnapshot) -> some View {
        switch snapshot.status {
        case .idle, .available:
            EmptyView()
        case .refreshing:
            EmptyView()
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

    private func color(for tint: UsageSnapshotSummaryFormatter.MetricTint) -> Color {
        switch tint {
        case .primary:
            return .primary
        case .green:
            return .green
        case .yellow:
            return .yellow
        case .orange:
            return .orange
        case .red:
            return .red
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

    private func iconName(for provider: ProviderID) -> String {
        provider.menuBarSystemImageName
    }

    private func cardBackground(for snapshot: UsageSnapshot) -> Color {
        Color.secondary.opacity(0.06)
    }
}
