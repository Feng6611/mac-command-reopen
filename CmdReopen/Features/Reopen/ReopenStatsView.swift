//
//  ReopenStatsView.swift
//  CmdReopen
//

import SwiftUI
#if canImport(Charts)
import Charts
#endif

enum StatTimeRange: CaseIterable {
    case day
    case week
    case month

    /// Resolved through `AppLanguage`, not a bare `String(localized:)`: this
    /// title is built outside a SwiftUI `Text`, so nothing else would apply the
    /// language chosen in Settings.
    @MainActor
    var title: String {
        switch self {
        case .day:   return AppLanguage.shared.string("By Day")
        case .week:  return AppLanguage.shared.string("By Week")
        case .month: return AppLanguage.shared.string("By Month")
        }
    }
}

// MARK: - Animating Number

private struct AnimatingNumber: View, Animatable {
    var value: Double
    var font: Font

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value))")
            .font(font)
            .monospacedDigit()
    }
}

// MARK: - Main View

struct ReopenStatsView: View {
    @EnvironmentObject private var reopenStatsStore: ReopenStatsStore
    /// `SectionHeader`, `MetricTile`, and `EmptyStateView` take plain `String`,
    /// so their copy has to be resolved here rather than by `Text`'s
    /// environment locale.
    @ObservedObject private var appLanguage = AppLanguage.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var timeRange: StatTimeRange = .day
    @State private var heroTarget: Double = 0
    @State private var appeared = false
    @State private var reviewRequestTask: Task<Void, Never>?

    private var trendData: [(date: Date, count: Int)] {
        switch timeRange {
        case .day:   return reopenStatsStore.dailyStats(last: 30)
        case .week:  return reopenStatsStore.weeklyStats(last: 12)
        case .month: return reopenStatsStore.monthlyStats(last: 12)
        }
    }

    private var trendMaxCount: Int {
        trendData.map(\.count).max() ?? 1
    }

    private var activeDaysInLast30: Int {
        reopenStatsStore.dailyStats(last: 30).filter { $0.count > 0 }.count
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.lg) {
                heroSection
                trendSection
                topAppsSection
            }
            .padding(DS.Spacing.xl)
        }
        .onAppear {
            guard !appeared else { return }
            appeared = true
            updateHeroTotal()
            reviewRequestTask?.cancel()
            reviewRequestTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled,
                      SettingsWindowController.shared.isVisible,
                      NSApp.keyWindow != nil,
                      !SettingsNavigationModel.shared.isPresenting else {
                    return
                }
                _ = reopenStatsStore.requestReviewIfEligible(for: .statsOpened)
            }
        }
        .onDisappear {
            reviewRequestTask?.cancel()
            reviewRequestTask = nil
        }
        .onChange(of: reopenStatsStore.totalSuccessfulReopens) { _ in
            updateHeroTotal()
        }
        .transaction { transaction in
            if reduceMotion { transaction.animation = nil; transaction.disablesAnimations = true }
        }
    }

    private func updateHeroTotal() {
        let total = Double(reopenStatsStore.totalSuccessfulReopens)
        if reduceMotion {
            heroTarget = total
        } else {
            withAnimation(.easeOut(duration: 0.8)) {
                heroTarget = total
            }
        }
    }

    // MARK: - Hero

    private var heroSection: some View {
        GroupBox {
            HStack(alignment: .center, spacing: DS.Spacing.lg) {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    AnimatingNumber(
                        value: heroTarget,
                        font: DS.Typography.displayHero
                    )
                    .foregroundStyle(.primary)

                    Text(appLanguage.string("total reopens"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: DS.Spacing.md)

                HStack(spacing: DS.Spacing.sm) {
                    MetricTile(
                        title: appLanguage.string("Today"),
                        value: reopenStatsStore.todayCount.formatted(),
                        systemImage: "sun.max.fill",
                        tint: .orange
                    )
                    MetricTile(
                        title: appLanguage.string("Active"),
                        value: appLanguage.string(
                            localized: "\(activeDaysInLast30)d",
                            comment: "Compact day count on the Active stat tile, e.g. '12d'. Use the locale's shortest natural day unit."
                        ),
                        systemImage: "calendar",
                        tint: .teal
                    )
                }
                .opacity(appeared ? 1 : 0)
                .offset(x: appeared ? 0 : 12)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.5).delay(0.3), value: appeared)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .groupBoxStyle(.dsStats)
    }

    // MARK: - Trend

    private var trendSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                SectionHeader(title: appLanguage.string("Trend"), subtitle: timeRangeSubtitle) {
                    Picker("", selection: $timeRange) {
                        ForEach(StatTimeRange.allCases, id: \.self) { range in
                            Text(range.title).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(minWidth: 220)
                }

                let allZero = trendData.allSatisfy { $0.count == 0 }

                ZStack {
#if canImport(Charts)
                    ChartsTrendView(data: trendData, timeRange: timeRange)
                        .frame(height: 120)
#else
                    FallbackTrendView(data: trendData, maxCount: trendMaxCount, timeRange: timeRange)
                        .frame(height: 120)
#endif

                    if allZero {
                        VStack(spacing: DS.Spacing.sm) {
                            EmptyStateView(
                                systemImage: "chart.bar",
                                text: appLanguage.string("Start using Command Reopen to see trends")
                            )
                            Button(appLanguage.string("Learn Mac window shortcuts")) {
                                SettingsNavigationModel.shared.presentMacShortcuts()
                            }
                        }
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: timeRange)
            }
        }
        .groupBoxStyle(.dsStats)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 8)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.5).delay(0.2), value: appeared)
    }

    // MARK: - Top Apps

    private var topAppsStartDate: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        switch timeRange {
        case .day:   return calendar.date(byAdding: .day, value: -30, to: today) ?? today
        case .week:  return calendar.date(byAdding: .weekOfYear, value: -12, to: today) ?? today
        case .month: return calendar.date(byAdding: .month, value: -12, to: today) ?? today
        }
    }

    private var topAppsForTimeRange: [ReopenStatsStore.AppStat] {
        let filtered = reopenStatsStore.topApps(5, since: topAppsStartDate)
        if filtered.isEmpty {
            return reopenStatsStore.topApps(5)
        }
        return filtered
    }

    private var topAppsSubtitle: String {
        let filtered = reopenStatsStore.topApps(5, since: topAppsStartDate)
        if filtered.isEmpty {
            return appLanguage.string("All time")
        }
        return timeRangeSubtitle
    }

    private var topAppsSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                SectionHeader(title: appLanguage.string("Top Apps"), subtitle: topAppsSubtitle)

                let topApps = topAppsForTimeRange
                if topApps.isEmpty {
                    EmptyStateView(
                        systemImage: "app.dashed",
                        text: appLanguage.string("No reopen activity yet")
                    )
                    .frame(height: 58)
                } else {
#if canImport(Charts)
                    ChartsTopAppsView(apps: topApps)
                        .frame(height: CGFloat(topApps.count) * 26 + 6)
#else
                    FallbackTopAppsView(apps: topApps, maxCount: topApps.first?.count ?? 1)
#endif
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: timeRange)
        }
        .groupBoxStyle(.dsStats)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 8)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.5).delay(0.35), value: appeared)
    }

    private var timeRangeSubtitle: String {
        switch timeRange {
        case .day:   return appLanguage.string("Last 30 days")
        case .week:  return appLanguage.string("Last 12 weeks")
        case .month: return appLanguage.string("Last 12 months")
        }
    }
}

// MARK: - Charts Trend

#if canImport(Charts)
private struct ChartsTrendView: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
    let data: [(date: Date, count: Int)]
    let timeRange: StatTimeRange

    var body: some View {
        Chart {
            ForEach(Array(data.enumerated()), id: \.offset) { _, item in
                BarMark(
                    x: .value(appLanguage.string("Date"), item.date, unit: calendarUnit),
                    y: .value(appLanguage.string("Count"), item.count)
                )
                .foregroundStyle(item.count > 0 ? DS.Colors.brandPrimary : Color.secondary.opacity(0.18))
                .cornerRadius(3)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.3))
                AxisValueLabel(format: xAxisFormat)
                    .font(.system(size: 9))
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.3))
                AxisValueLabel()
                    .font(.system(size: 9))
            }
        }
    }

    private var calendarUnit: Calendar.Component {
        switch timeRange {
        case .day:   return .day
        case .week:  return .weekOfYear
        case .month: return .month
        }
    }

    private var xAxisFormat: Date.FormatStyle {
        switch timeRange {
        case .day:   return .dateTime.month(.abbreviated).day()
        case .week:  return .dateTime.month(.abbreviated).day()
        case .month: return .dateTime.month(.abbreviated)
        }
    }
}

// MARK: - Charts Top Apps

private struct ChartsTopAppsView: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
    let apps: [ReopenStatsStore.AppStat]

    var body: some View {
        Chart {
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                BarMark(
                    x: .value(appLanguage.string("Count"), app.count),
                    y: .value(appLanguage.string("App"), app.displayName)
                )
                .foregroundStyle(topAppColor(at: index))
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .annotation(position: .trailing, alignment: .leading, spacing: 4) {
                    Text("\(app.count)")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .chartYAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.primary)
            }
        }
        .chartXAxis(.hidden)
    }

    // The most-restored app leads in the brand colour; the rest stay multi-hue
    // so the bars remain tellable apart. Shared with the fallback view below.
    private static let barColors: [Color] = [DS.Colors.brandPrimary, .blue, .teal, .orange, .pink, .indigo]

    private func topAppColor(at index: Int) -> Color {
        Self.barColors[index % Self.barColors.count]
    }
}
#endif

// MARK: - Fallback Trend

private struct FallbackTrendView: View {
    @ObservedObject private var appLanguage = AppLanguage.shared
    let data: [(date: Date, count: Int)]
    let maxCount: Int
    let timeRange: StatTimeRange

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(data.enumerated()), id: \.offset) { _, item in
                VStack(spacing: 4) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(DS.Colors.brandPrimary.opacity(item.count > 0 ? 1 : 0.15))
                        .frame(height: barHeight(for: item.count))
                }
            }
        }
        .padding(.bottom, 20)
        .overlay(alignment: .bottom) {
            xAxisLabels
        }
    }

    private func barHeight(for count: Int) -> CGFloat {
        guard maxCount > 0 else { return 3 }
        return max(3, CGFloat(count) / CGFloat(maxCount) * 110)
    }

    private var xAxisLabels: some View {
        HStack {
            if let first = data.first {
                Text(formatLabel(first.date))
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
            }
            Spacer()
            if let last = data.last {
                Text(formatLabel(last.date))
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
            }
        }
    }

    /// A fixed `dateFormat` would render "Jul 27" in every language. The
    /// locale-aware style also has to be the app's chosen language, not the
    /// system's.
    private func formatLabel(_ date: Date) -> String {
        switch timeRange {
        case .day, .week:
            return date.formatted(.dateTime.month(.abbreviated).day().locale(appLanguage.locale))
        case .month:
            return date.formatted(.dateTime.month(.abbreviated).locale(appLanguage.locale))
        }
    }
}

// MARK: - Fallback Top Apps

private struct FallbackTopAppsView: View {
    let apps: [ReopenStatsStore.AppStat]
    let maxCount: Int

    var body: some View {
        VStack(spacing: DS.Spacing.sm) {
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                HStack(spacing: DS.Spacing.sm) {
                    Text("\(index + 1)")
                        .font(DS.Typography.microSemibold)
                        .foregroundColor(.secondary)
                        .frame(width: 14, alignment: .leading)

                    Text(app.displayName)
                        .font(.system(size: 11))
                        .foregroundColor(.primary)
                        .frame(width: 78, alignment: .leading)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    GeometryReader { geometry in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(fallbackTopAppColor(at: index))
                            .frame(width: barWidth(for: app.count, in: geometry.size.width))
                    }
                    .frame(height: 18)

                    Text("\(app.count)")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                        .frame(width: 28, alignment: .leading)
                }
                .frame(height: 20)
            }
        }
    }

    private func barWidth(for count: Int, in totalWidth: CGFloat) -> CGFloat {
        guard maxCount > 0 else { return 4 }
        return max(4, CGFloat(count) / CGFloat(maxCount) * totalWidth)
    }

    private static let barColors: [Color] = [DS.Colors.brandPrimary, .blue, .teal, .orange, .pink, .indigo]

    private func fallbackTopAppColor(at index: Int) -> Color {
        Self.barColors[index % Self.barColors.count]
    }
}
