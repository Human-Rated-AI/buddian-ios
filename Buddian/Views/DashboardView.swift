import Charts
import SwiftUI

struct DashboardView: View {
    @State private var dashboard: DashboardResponse?
    @State private var isLoading = false

    private let currencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        return f
    }()

    private let intFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()

    var body: some View {
        NavigationStack {
            Group {
                if let dashboard {
                    List {
                        totalsSection(dashboard)
                        todaySection(dashboard)
                        dailySection(dashboard.daily)
                        videosSection(dashboard.videos)
                    }
                    .listStyle(.insetGrouped)
                } else if isLoading {
                    ProgressView("Loading dashboard...")
                } else {
                    EmptyStateView(
                        icon: "chart.bar",
                        title: "No earnings yet",
                        message: "Create videos and get views to start earning."
                    )
                }
            }
            .navigationTitle("Dashboard")
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func totalsSection(_ data: DashboardResponse) -> some View {
        Section("Lifetime") {
            HStack {
                Label("Earned", systemImage: "dollarsign.circle")
                Spacer()
                Text(currency(data.totals.fiatEarnedUsd))
                    .fontWeight(.semibold)
            }
            HStack {
                Label("Views", systemImage: "eye")
                Spacer()
                Text(integer(data.totals.views))
            }
            HStack {
                Label("Unique viewers", systemImage: "person.2")
                Spacer()
                Text(integer(data.totals.uniqueViewers))
            }
            HStack {
                Label("Seconds watched", systemImage: "clock")
                Spacer()
                Text(integer(data.totals.secondsWatched))
            }
            HStack {
                Label("Videos", systemImage: "film")
                Spacer()
                Text(integer(data.totals.videoCount))
            }
        }
    }

    private func todaySection(_ data: DashboardResponse) -> some View {
        Section("Today") {
            HStack {
                Label("Earned", systemImage: "dollarsign.circle")
                Spacer()
                Text(currency(data.today.earnedUsd))
                    .fontWeight(.semibold)
            }
            HStack {
                Label("Seconds watched", systemImage: "clock")
                Spacer()
                Text(integer(data.today.secondsWatched))
            }
            HStack {
                Label("Views", systemImage: "eye")
                Spacer()
                Text(integer(data.today.views))
            }
        }
    }

    private func dailySection(_ daily: [DashboardDay]) -> some View {
        Section("Last 30 days") {
            if daily.isEmpty {
                Text("No activity yet")
                    .foregroundStyle(.secondary)
            } else {
                Chart {
                    ForEach(daily) { entry in
                        BarMark(
                            x: .value("Date", entry.dateValue ?? .now),
                            y: .value("Earned", entry.earnedUsd)
                        )
                        .foregroundStyle(Color.accentColor)
                    }
                }
                .frame(height: 160)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        AxisGridLine()
                    }
                }
            }
        }
    }

    private func videosSection(_ videos: [DashboardVideo]) -> some View {
        Section("Videos") {
            if videos.isEmpty {
                Text("No videos with views yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(videos, id: \.videoId) { video in
                    HStack {
                        if let string = video.thumbnailUrl, let url = URL(string: string) {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image):
                                    image.resizable().scaledToFill()
                                default:
                                    Rectangle().fill(.quaternary)
                                }
                            }
                            .frame(width: 64, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(video.title)
                                .font(.subheadline)
                                .lineLimit(1)
                            Text("#\(video.videoId) · \(integer(video.views)) views · \(integer(video.secondsWatched))s")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(currency(video.fiatEarnedUsd))
                            .font(.subheadline)
                            .fontWeight(.medium)
                    }
                }
            }
        }
    }

    private func currency(_ value: Double) -> String {
        currencyFormatter.string(from: NSNumber(value: value)) ?? "$0.00"
    }

    private func integer(_ value: Double) -> String {
        intFormatter.string(from: NSNumber(value: value)) ?? "0"
    }

    private func integer(_ value: Int) -> String {
        intFormatter.string(from: NSNumber(value: value)) ?? "0"
    }

    private func load() async {
        isLoading = true
        do {
            dashboard = try await APIClient.shared.fetchDashboard()
        } catch {
            NSLog("[Dashboard] Load failed: \(error)")
        }
        isLoading = false
    }
}

#Preview {
    DashboardView()
}
