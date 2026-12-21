import SwiftUI

@main struct ClaudeComputerUseApp: App {
    @ViewState private var model = Console(openDemo: CommandLine.arguments.contains("--sandbox-demo"))
    @ViewState private var overlay = StatusPanel()
    private let title = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        ?? "Claude Computer Use"

    var body: some Scene {
        Window(Text(verbatim: title), id: "main") {
            Workspace(model: model)
                .frame(minWidth: WorkspaceLayout.minimum.width, minHeight: WorkspaceLayout.minimum.height)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate()
                }
                .onChange(of: model.session?.active, initial: true) { _, running in
                    if running == true, let s = model.session {
                        let label = model.selected?.app.localizedName ?? "Selected app"
                        overlay.show(s, context: model.live ? "Live • " + label : "Sandbox")
                    } else {
                        overlay.hide()
                    }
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
