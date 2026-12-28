import Foundation

enum TimeText {
    static func string(for date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone

        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)
        ).day
        switch days {
        case 0:
            formatter.dateFormat = "'오늘' H:mm"
        case 1:
            formatter.dateFormat = "'어제' H:mm"
        default:
            formatter.dateFormat = "M월 d일 H:mm"
        }
        return formatter.string(from: date)
    }
}
