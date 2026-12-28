import AppKit
import SwiftUI

@main
struct ShotnoteMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = LibraryModel()

    var body: some Scene {
        Window("Shotnote", id: "main") {
            MainView(model: model)
                .frame(minWidth: 620, minHeight: 420)
                .task { model.activate() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.activate()
                }
        }
        .defaultSize(width: 760, height: 560)
        .windowResizability(.contentMinSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if AppEnvironment.syncEnabled {
            NSApplication.shared.registerForRemoteNotifications()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
