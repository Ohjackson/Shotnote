import SwiftUI
import UIKit

@main
struct ShotnoteApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = LibraryModel()

    var body: some Scene {
        WindowGroup {
            NoteListView(model: model)
                .task {
                    if AppEnvironment.syncEnabled {
                        UIApplication.shared.registerForRemoteNotifications()
                    }
                }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { model.activate() }
        }
    }
}
