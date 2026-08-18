//
//  PhotoLibraryService.swift
//  Zappe
//
//  Centralizes all access to the Photos library: authorization,
//  grouping media (photos + videos) by month, fetching a month's
//  assets and deleting them. Works with assets stored locally as
//  well as in iCloud (network access is enabled when loading media).
//

import Photos
import SwiftUI

/// Storage used by the library, split by location (device / iCloud) and media type.
struct StorageStats: Equatable, Sendable {
    var devicePhotos: Int64 = 0
    var deviceVideos: Int64 = 0
    var iCloudPhotos: Int64 = 0
    var iCloudVideos: Int64 = 0

    var deviceTotal: Int64 { devicePhotos + deviceVideos }
    var iCloudTotal: Int64 { iCloudPhotos + iCloudVideos }
}

@MainActor
final class PhotoLibraryService: ObservableObject {
    @Published var months: [MonthSection] = []
    @Published var authorizationStatus: PHAuthorizationStatus = .notDetermined
    @Published var isLoading: Bool = false
    @Published var storage: StorageStats?
    @Published var isComputingStorage: Bool = false

    private let calendar = Calendar.current

    // MARK: - Authorization

    func requestAccessAndLoad() {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        authorizationStatus = current

        if current == .authorized || current == .limited {
            loadMonths()
            return
        }

        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                self.authorizationStatus = status
                if status == .authorized || status == .limited {
                    self.loadMonths()
                }
            }
        }
    }

    // MARK: - Months

    func loadMonths() {
        isLoading = true
        let calendar = self.calendar

        Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.predicate = NSPredicate(
                format: "mediaType == %d || mediaType == %d",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaType.video.rawValue
            )
            let assets = PHAsset.fetchAssets(with: options)

            // Months only (dates) — fast, so the UI shows immediately.
            var counts: [String: (year: Int, month: Int, photos: Int, videos: Int)] = [:]
            assets.enumerateObjects { asset, _, _ in
                guard let date = asset.creationDate ?? asset.modificationDate else { return }
                let comps = calendar.dateComponents([.year, .month], from: date)
                guard let year = comps.year, let month = comps.month else { return }
                let key = "\(year)-\(month)"
                var entry = counts[key] ?? (year, month, 0, 0)
                if asset.mediaType == .video { entry.videos += 1 } else { entry.photos += 1 }
                counts[key] = entry
            }

            let sections = counts.values
                .map { MonthSection(year: $0.year, month: $0.month, photoCount: $0.photos, videoCount: $0.videos) }
                .sorted { ($0.year, $0.month) > ($1.year, $1.month) }

            await MainActor.run {
                self.months = sections
                self.isLoading = false
            }
        }
    }

    // MARK: - Storage (computed on demand)

    /// Computes storage usage (device vs iCloud, photos vs videos). Heavy — only run when requested.
    func computeStorage() {
        guard !isComputingStorage else { return }
        isComputingStorage = true

        Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.predicate = NSPredicate(
                format: "mediaType == %d || mediaType == %d",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaType.video.rawValue
            )
            let assets = PHAsset.fetchAssets(with: options)

            var stats = StorageStats()
            assets.enumerateObjects { asset, _, _ in
                let isVideo = asset.mediaType == .video
                for resource in PHAssetResource.assetResources(for: asset) {
                    let size: Int64
                    if let s = resource.value(forKey: "fileSize") as? Int64 {
                        size = s
                    } else if let s = resource.value(forKey: "fileSize") as? Int {
                        size = Int64(s)
                    } else {
                        continue
                    }
                    let locallyAvailable = (resource.value(forKey: "locallyAvailable") as? Bool) ?? true
                    switch (isVideo, locallyAvailable) {
                    case (false, true): stats.devicePhotos += size
                    case (true, true): stats.deviceVideos += size
                    case (false, false): stats.iCloudPhotos += size
                    case (true, false): stats.iCloudVideos += size
                    }
                }
            }

            // Freeze into a `let` before crossing the concurrency boundary
            // (avoids "captured var in concurrently-executing code" under Swift 6).
            let finalStats = stats

            await MainActor.run {
                self.storage = finalStats
                self.isComputingStorage = false
            }
        }
    }

    // MARK: - Assets for a month

    func fetchAssets(for section: MonthSection) -> [PHAsset] {
        // Use the SAME date logic as the month grouping (creationDate ?? modificationDate)
        // so the swiper always contains exactly what the home card counts.
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "mediaType == %d || mediaType == %d",
            PHAssetMediaType.image.rawValue,
            PHAssetMediaType.video.rawValue
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]

        let calendar = self.calendar
        let fetched = PHAsset.fetchAssets(with: options)
        var result: [PHAsset] = []
        fetched.enumerateObjects { asset, _, _ in
            guard let date = asset.creationDate ?? asset.modificationDate else { return }
            let comps = calendar.dateComponents([.year, .month], from: date)
            if comps.year == section.year && comps.month == section.month {
                result.append(asset)
            }
        }
        return result
    }

    /// Most recent asset of a month, used as the card thumbnail.
    func representativeAsset(for section: MonthSection) -> PHAsset? {
        guard let interval = section.dateInterval else { return nil }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "(mediaType == %d || mediaType == %d) && creationDate >= %@ && creationDate < %@",
            PHAssetMediaType.image.rawValue,
            PHAssetMediaType.video.rawValue,
            interval.start as NSDate,
            interval.end as NSDate
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        return PHAsset.fetchAssets(with: options).firstObject
    }

    // MARK: - Deletion

    /// Estimated total size on disk of the given assets, in bytes.
    /// Uses the resource `fileSize` value (covers photos, videos and their
    /// paired resources such as Live Photo videos).
    func totalSize(of assets: [PHAsset]) -> Int64 {
        var total: Int64 = 0
        for asset in assets {
            for resource in PHAssetResource.assetResources(for: asset) {
                if let size = resource.value(forKey: "fileSize") as? Int64 {
                    total += size
                } else if let size = resource.value(forKey: "fileSize") as? Int {
                    total += Int64(size)
                }
            }
        }
        return total
    }

    func delete(_ assets: [PHAsset]) async -> Bool {
        guard !assets.isEmpty else { return true }
        let identifiers = assets.map { $0.localIdentifier }
        let toDelete = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)

        return await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(toDelete)
            } completionHandler: { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
