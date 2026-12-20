import SwiftUI

@main struct ClaudeComputerUseApp: App {
    @ViewState private var model = Console(openDemo: CommandLine.arguments.contains("--sandbox-demo"))
    @ViewState private var overlay = StatusPanel()

    var body: some Scene {
        Window("Claude Computer Use", id: "main") {
            Workspace(model: model)
                .frame(minWidth: 920, minHeight: 650)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate()
                }
                .onChange(of: model.session?.active, initial: true) { _, running in
                    if running == true, let s = model.session {
                        overlay.show(s)
                    } else {
                        overlay.hide()
                    }
                }
                .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
                    model.expire(at: .now)
                }
                .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification))
            { _ in close() }
                .onReceive(
                    NSWorkspace.shared.notificationCenter.publisher(
                        for: NSWorkspace.sessionDidResignActiveNotification)
                ) { _ in close() }
                .onReceive(
                    NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification)
                ) { _ in close() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) {
                    _ in
                    model.voice.stop()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didHideNotification)) { _ in
                    close()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { _ in
                    close()
                }
                .onDisappear { close() }
        }
        .defaultSize(width: 1020, height: 724)
        .windowResizability(.contentMinSize)
        .commands { CommandGroup(replacing: .newItem) {} }
    }

    private func close() {
        overlay.hide()
        model.reset()
    }
}

// Explicitly use the property wrapper. Some CLT SDKs also expose a State macro
// whose plug-in ships only with the full IDE.
typealias ViewState<Value> = SwiftUI.State<Value>
