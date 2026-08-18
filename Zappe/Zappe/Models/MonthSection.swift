//
//  MonthSection.swift
//  Zappe
//
//  Represents a month bucket of media (photos + videos).
//  Uses year/month integers instead of a localized string to avoid
//  locale-related parsing bugs when navigating between screens.
//

import Foundation

struct MonthSection: Hashable, Identifiable {
    let year: Int
    let month: Int
    var photoCount: Int = 0
    var videoCount: Int = 0

    var id: String { "\(year)-\(month)" }

    /// Only year and month define identity (counts can refresh without breaking navigation).
    static func == (lhs: MonthSection, rhs: MonthSection) -> Bool {
        lhs.year == rhs.year && lhs.month == rhs.month
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(year)
        hasher.combine(month)
    }

    var totalCount: Int { photoCount + videoCount }

    /// First day of the month.
    var date: Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
    }

    /// Half-open interval [start, end] covering the whole month.
    var dateInterval: DateInterval? {
        let calendar = Calendar.current
        guard let start = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
        return DateInterval(start: start, end: end)
    }

    var displayName: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        formatter.locale = .current
        return formatter.string(from: date).capitalized
    }

    var isCurrentMonth: Bool {
        let comps = Calendar.current.dateComponents([.year, .month], from: Date())
        return comps.year == year && comps.month == month
    }
}
