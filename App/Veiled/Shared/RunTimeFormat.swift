import Foundation

/// Formats a next-run date the way the interface shows it: "Today, 3:00 AM",
/// "Tomorrow, 3:00 AM", or "Dec 16, 3:00 AM".
enum RunTimeFormat {
    private static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.amSymbol = "AM"
        formatter.pmSymbol = "PM"
        return formatter
    }()

    private static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    static func label(for date: Date, relativeTo now: Date, calendar: Calendar = .current) -> String {
        let timeText = time.string(from: date)
        if calendar.isDate(date, inSameDayAs: now) {
            return "Today, \(timeText)"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Tomorrow, \(timeText)"
        }
        return "\(day.string(from: date)), \(timeText)"
    }

    /// Formats a past date inside a sentence: "today at 9:41 AM", "yesterday at 9:41 AM",
    /// or "Dec 16 at 9:41 AM".
    static func pastLabel(for date: Date, relativeTo now: Date, calendar: Calendar = .current) -> String {
        let timeText = time.string(from: date)
        if calendar.isDate(date, inSameDayAs: now) {
            return "today at \(timeText)"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "yesterday at \(timeText)"
        }
        return "\(day.string(from: date)) at \(timeText)"
    }
}
