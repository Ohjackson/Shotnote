import Foundation

enum AppEnvironment {
    static let appGroup = "group.com.ohjackson.shotnote"
    static let containerID = "iCloud.com.ohjackson.shotnote"

    /// false면 CloudKit 객체를 만들지 않는다. 권한 없는 빌드에서 CKContainer를 만들면 앱이 종료된다.
    static var syncEnabled: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["SHOTNOTE_NO_SYNC"] == "1" { return false }
        #endif
        return true
    }

    static var storeRoot: URL {
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["SHOTNOTE_ROOT"], !path.isEmpty {
            return URL(filePath: path, directoryHint: .isDirectory)
        }
        #endif
        #if os(iOS)
        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            return group
        }
        #endif
        return URL.applicationSupportDirectory.appending(path: "Shotnote", directoryHint: .isDirectory)
    }
}
