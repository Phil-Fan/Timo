import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    private var floatingBall: FloatingBallController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let ball = FloatingBallController(model: model)
        floatingBall = ball
        ball.setVisible(model.settings.showFloatingBall)
        ball.observeVisibility()

        if model.settings.notificationsEnabled {
            Task { _ = await NotificationScheduler.requestAuthorization() }
        }

        model.updates.startAutomaticChecks()

        #if DEBUG
        // 开发期检查设置窗口的焦点：TOMATO_OPEN_SETTINGS=1 时自动打开设置并打印状态。
        if ProcessInfo.processInfo.environment["TOMATO_OPEN_SETTINGS"] == "1" {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1200))
                SettingsLauncher.open?()
                try? await Task.sleep(for: .milliseconds(1600))

                let settingsWindow = NSApp.windows.first {
                    $0.identifier?.rawValue == "com.apple.SwiftUI.Settings"
                }
                let windows = NSApp.windows
                    .map { "\($0.className) visible=\($0.isVisible) key=\($0.isKeyWindow)" }
                    .joined(separator: ", ")
                NSLog(
                    "设置窗口诊断：active=%@ policy=%@ windows=[%@] settingsKey=%@",
                    NSApp.isActive ? "true" : "false",
                    String(NSApp.activationPolicy().rawValue),
                    windows,
                    settingsWindow?.isKeyWindow == true ? "true" : "false"
                )
            }
        }
        #endif
    }

    func applicationDidResignActive(_ notification: Notification) {
        floatingBall?.collapse()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct TomatoTimerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openSettings) private var openSettings

    var body: some Scene {
        MenuBarExtra {
            PopoverView(model: appDelegate.model)
                .frame(width: 320)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: appDelegate.model.engine.menuBarSymbol)

                if !appDelegate.model.engine.menuBarText.isEmpty {
                    Text(appDelegate.model.engine.menuBarText)
                        .monospacedDigit()
                }

                if appDelegate.model.updates.pendingRelease != nil {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.blue)
                        .help("有新版本可以更新")
                }
            }
            .onAppear {
                // 菜单栏场景里才有 openSettings，存起来供悬浮球里的设置按钮使用。
                SettingsLauncher.open = { openSettings() }
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: appDelegate.model)
        }
    }
}
