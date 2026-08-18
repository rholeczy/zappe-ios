//
//  ProgressStore.swift
//  Zappe
//
//  Persists per-month sorting progress so a review can be resumed later.
//  For each month we remember which assets were marked to zap or to keep;
//  the current position is simply the number of already-reviewed assets.
//

import SwiftUI

struct MonthProgress: Codable, Equatable {
    var zapped: [String] = []   // localIdentifiers pending deletion
    var kept: [String] = []     // localIdentifiers kept

    var reviewedCount: Int { zapped.count + kept.count }
    var isEmpty: Bool { zapped.isEmpty && kept.isEmpty }
}

@MainActor
final class ProgressStore: ObservableObject {
    @Published private(set) var progress: [String: MonthProgress] = [:]

    private let key = "SortingProgress"

    init() { load() }

    func entry(for id: String) -> MonthProgress? { progress[id] }

    func reviewedCount(for id: String) -> Int { progress[id]?.reviewedCount ?? 0 }

    func save(_ value: MonthProgress, for id: String) {
        if value.isEmpty {
            clear(for: id)
        } else {
            progress[id] = value
            persist()
        }
    }

    func clear(for id: String) {
        guard progress[id] != nil else { return }
        progress[id] = nil
        persist()
    }

    // MARK: - Persistence

    private func persist() {
        if let data = try? JSONEncoder().encode(progress) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: MonthProgress].self, from: data) else { return }
        progress = decoded
    }
}
