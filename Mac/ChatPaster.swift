import AppKit
import ApplicationServices

/// 「채팅에 넣기」로 붙여넣을 앱.
enum ChatApp: String, CaseIterable, Identifiable {
    case claude, codex

    var id: Self { self }

    var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .claude: "com.anthropic.claudefordesktop"
        // Codex는 ChatGPT.app으로 설치되지만 식별자는 이 값이다.
        case .codex: "com.openai.codex"
        }
    }
}

/// 고른 채팅 앱의 입력창에 이미지와 글을 차례로 붙여넣는다.
/// 이미지와 글을 한 번에 붙여넣으면 이미지만 받는 채팅창이 많다.
@MainActor
struct ChatPaster {
    enum Failure: Error {
        case needsPermission, notRunning(ChatApp), interrupted

        var message: String {
            switch self {
            case .needsPermission: "시스템 설정 > 손쉬운 사용에서 Shotnote를 켠 뒤 다시 눌러 주세요."
            case .notRunning(let app): "\(app.name)를 먼저 켜 주세요."
            case .interrupted: "다 붙여넣지 못했습니다. 채팅 입력창을 확인해 주세요."
            }
        }
    }

    func paste(_ items: [PasteboardWriter.Item], into app: ChatApp) async throws {
        guard let target = NSRunningApplication
            .runningApplications(withBundleIdentifier: app.bundleIdentifier)
            .first(where: { !$0.isTerminated }), let url = target.bundleURL
        else { throw Failure.notRunning(app) }
        // kAXTrustedCheckOptionPrompt는 Swift 6에서 바로 쓸 수 없어 값을 적는다.
        guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) else {
            throw Failure.needsPermission
        }

        let writer = PasteboardWriter()
        let pasteboard = NSPasteboard.general
        try writer.writeImages(items, to: pasteboard)
        let written = pasteboard.changeCount

        NSApp.yieldActivation(to: target)
        // Dock 아이콘을 누른 것처럼 열어, 창을 닫거나 최소화해 둔 경우에도 창이 나오게 한다.
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        for _ in 0..<40 where !isFrontmost(target) {
            try await Task.sleep(for: .milliseconds(50))
        }
        // 창이 앞으로 온 뒤 입력창에 커서가 돌아올 시간을 준다.
        try await Task.sleep(for: .milliseconds(300))
        guard isFrontmost(target), pasteboard.changeCount == written else { throw Failure.interrupted }
        try pressPaste()

        // 채팅 앱이 이미지를 읽기 전에 클립보드를 바꾸면 이미지가 빠진다.
        try await Task.sleep(for: .milliseconds(1000))
        guard isFrontmost(target), pasteboard.changeCount == written else { throw Failure.interrupted }
        try writer.writeText(items, to: pasteboard)
        try pressPaste()
    }

    private func isFrontmost(_ app: NSRunningApplication) -> Bool {
        NSWorkspace.shared.frontmostApplication == app
    }

    private func pressPaste() throws {
        let keyV: CGKeyCode = 9
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: keyV, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: keyV, keyDown: false)
        else { throw Failure.interrupted }
        for event in [down, up] {
            event.flags = .maskCommand
            event.post(tap: .cghidEventTap)
        }
    }
}
