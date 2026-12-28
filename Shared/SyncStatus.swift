import Foundation

enum SyncStatus: Equatable, Sendable {
    case syncing
    case upToDate
    case pending(Int)
    case needsSignIn
    case failed

    var symbolName: String {
        switch self {
        case .syncing, .pending: "icloud.and.arrow.up"
        case .upToDate: "checkmark.icloud"
        case .needsSignIn: "icloud.slash"
        case .failed: "exclamationmark.icloud"
        }
    }

    var phoneText: String {
        switch self {
        case .syncing: "동기화 중"
        case .upToDate: "iCloud에 모두 올림"
        case .pending(let count): "올리는 중 \(count)개"
        case .needsSignIn: "iCloud에 로그인해 주세요"
        case .failed: "동기화하지 못했습니다"
        }
    }

    func macText(lastSyncedAt: Date?, now: Date) -> String {
        guard self == .upToDate else { return phoneText }
        let minutes = Int(now.timeIntervalSince(lastSyncedAt ?? now) / 60)
        if minutes < 1 { return "방금 동기화됨" }
        if minutes < 60 { return "\(minutes)분 전 동기화됨" }
        return "\(minutes / 60)시간 전 동기화됨"
    }
}
