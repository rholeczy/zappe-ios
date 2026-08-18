//
//  ContentView.swift
//  Zappe
//
//
import SwiftUI
import Photos

struct ContentView: View {
    @EnvironmentObject private var library: PhotoLibraryService
    @EnvironmentObject private var progressStore: ProgressStore

    private let zappedMonthsKey = "ZappedMonths"
    @State private var zappedMonths: Set<String> = []

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        NavigationStack {
            ZappeHeaderContainer {
                content
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationDestination(for: MonthSection.self) { section in
                MonthDetailView(section: section, onCompleted: {
                    if !section.isCurrentMonth {
                        zappedMonths.insert(section.id)
                        saveZappedMonths()
                    }
                    library.loadMonths()
                })
                .environmentObject(library)
                .environmentObject(progressStore)
            }
            .onAppear {
                library.requestAccessAndLoad()
                loadZappedMonths()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch library.authorizationStatus {
        case .denied, .restricted:
            permissionView
        default:
            if library.months.isEmpty && library.isLoading {
                Spacer()
                ProgressView("LoadingView_LoadingLabel")
                Spacer()
            } else if library.months.isEmpty {
                emptyView
            } else {
                monthsGrid
            }
        }
    }

    private var monthsGrid: some View {
        ScrollView {
            StorageSummaryView()
                .padding(.horizontal)
                .padding(.top, 12)

            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(library.months) { section in
                    let reviewed = progressStore.reviewedCount(for: section.id)
                    let isDone = zappedMonths.contains(section.id)
                    NavigationLink(value: section) {
                        MonthCardView(
                            section: section,
                            isZapped: isDone,
                            reviewedCount: reviewed
                        )
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if reviewed > 0 || isDone {
                            Button(role: .destructive) {
                                resetMonth(section)
                            } label: {
                                Label("ContentView_ResetLabel", systemImage: "arrow.counterclockwise")
                            }
                        }
                    }
                }
            }
            .padding()
        }
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("ContentView_EmptyLabel")
                .font(.headline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var permissionView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "lock.shield")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("ContentView_PermissionLabel")
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button("ContentView_OpenSettingsLabel") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Persistence

    private func saveZappedMonths() {
        UserDefaults.standard.set(Array(zappedMonths), forKey: zappedMonthsKey)
    }

    private func loadZappedMonths() {
        if let array = UserDefaults.standard.array(forKey: zappedMonthsKey) as? [String] {
            zappedMonths = Set(array)
        }
    }

    /// Resets a month back to its untouched state (clears saved progress and the "done" mark).
    private func resetMonth(_ section: MonthSection) {
        Haptics.medium()
        progressStore.clear(for: section.id)
        if zappedMonths.remove(section.id) != nil {
            saveZappedMonths()
        }
    }
}

// MARK: - Month Card

struct MonthCardView: View {
    let section: MonthSection
    let isZapped: Bool
    var reviewedCount: Int = 0

    /// True while a review has been started but not finished (or awaiting deletion).
    private var isInProgress: Bool {
        reviewedCount > 0 && !isZapped
    }

    /// Deterministic solid color based on the month so cards look varied but stable.
    private var color: Color {
        let palette: [Color] = [
            .blue, .purple, .teal, .orange,
            .green, .indigo, .pink, .mint,
            .cyan, .red, .brown, .yellow
        ]
        let index = ((section.month - 1) % palette.count + palette.count) % palette.count
        return palette[index]
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(color)

            // Subtle decorative icon
            Image(systemName: "photo.stack.fill")
                .font(.system(size: 60))
                .foregroundColor(.white.opacity(0.15))
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

            // Text overlay
            VStack(alignment: .leading, spacing: 4) {
                Text(section.displayName)
                    .font(.headline.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(countLabel)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.9))

                if isInProgress {
                    ProgressView(value: Double(reviewedCount), total: Double(max(section.totalCount, 1)))
                        .tint(.white)
                        .padding(.top, 2)
                    Text("\(reviewedCount)/\(section.totalCount)")
                        .font(.caption2.bold())
                        .foregroundColor(.white.opacity(0.9))
                }
            }
            .padding(12)
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(alignment: .topLeading) {
            if section.isCurrentMonth {
                Text("ContentView_CurrentMonthLabel")
                    .font(.caption2.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.25), in: Capsule())
                    .padding(10)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isZapped {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(.white, .green)
                    .padding(10)
            } else if isInProgress {
                Label("ContentView_InProgressLabel", systemImage: "hourglass")
                    .labelStyle(.iconOnly)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(6)
                    .background(Color.black.opacity(0.25), in: Circle())
                    .padding(8)
            }
        }
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
    }

    private var countLabel: String {
        var parts: [String] = []
        if section.photoCount > 0 {
            parts.append(String(format: NSLocalizedString("ContentView_PhotoCountShort", comment: ""), section.photoCount))
        }
        if section.videoCount > 0 {
            parts.append(String(format: NSLocalizedString("ContentView_VideoCountShort", comment: ""), section.videoCount))
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Storage Summary

struct StorageSummaryView: View {
    @EnvironmentObject private var library: PhotoLibraryService

    private var storage: StorageStats? { library.storage }
    private var isLoading: Bool { library.isComputingStorage }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("StorageSummary_Title")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    library.computeStorage()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.accentColor)
                        .rotationEffect(.degrees(isLoading ? 360 : 0))
                        .animation(isLoading ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: isLoading)
                }
                .disabled(isLoading)
            }

            HStack(spacing: 12) {
                storageCard(
                    title: "StorageSummary_Device",
                    icon: "iphone",
                    tint: .blue,
                    total: storage?.deviceTotal,
                    photos: storage?.devicePhotos,
                    videos: storage?.deviceVideos
                )
                storageCard(
                    title: "StorageSummary_iCloud",
                    icon: "icloud.fill",
                    tint: .cyan,
                    total: storage?.iCloudTotal,
                    photos: storage?.iCloudPhotos,
                    videos: storage?.iCloudVideos
                )
            }
        }
    }

    private func storageCard(title: LocalizedStringKey, icon: String, tint: Color,
                             total: Int64?, photos: Int64?, videos: Int64?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundColor(tint)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
            }

            if let total, !isLoading {
                Text(Self.format(total))
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundColor(.primary)
                    .contentTransition(.numericText())
            } else {
                Text("—")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundColor(.secondary)
                    .redacted(reason: isLoading ? .placeholder : [])
            }

            HStack(spacing: 4) {
                Image(systemName: "photo.fill")
                    .font(.caption2)
                Text(Self.format(photos))
                    .font(.caption)
                Text("·").font(.caption)
                Image(systemName: "video.fill")
                    .font(.caption2)
                Text(Self.format(videos))
                    .font(.caption)
            }
            .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    private static func format(_ bytes: Int64?) -> String {
        guard let bytes else { return "—" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useGB, .useMB, .useKB]
        return formatter.string(fromByteCount: max(bytes, 0))
    }
}
