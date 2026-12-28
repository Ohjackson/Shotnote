import Foundation

struct Note: Codable, Identifiable, Sendable, Equatable {
    var id: UUID
    var comment: String
    var createdAt: Date
    var modifiedAt: Date
    var sentAt: Date?
    var imageName: String
    var needsUpload: Bool
    var systemFields: Data?
}

extension Date {
    /// CloudKit은 날짜의 밀리초 아래를 보존하지 않으므로, 저장 전에 맞춰 둔다.
    var millisecondPrecision: Date {
        Date(timeIntervalSinceReferenceDate: (timeIntervalSinceReferenceDate * 1000).rounded() / 1000)
    }
}
