import AppKit

/// 保存菜单栏场景里的 `openSettings` 动作。
/// 悬浮球里的视图不在 Scene 里，拿不到这个环境动作，所以统一从这里打开设置。
@MainActor
enum SettingsLauncher {
    static var open: (() -> Void)?
}

/// 保持普通 macOS 应用身份，让输入法在设置窗口编辑期间有稳定的前台应用。
@MainActor
enum SettingsWindowActivation {
    /// 窗口进入层级后激活应用。只在窗口不是 key 时抢焦点，避免打断输入法组合输入。
    static func takeFocus(of window: NSWindow) {
        Task { @MainActor in
            guard !window.isKeyWindow else { return }
            activate(window)
        }
    }

    /// 复用已有设置窗口时仍需主动显示窗口。
    static func focusSettingsWindow() {
        Task { @MainActor in
            guard let window = settingsWindow() else { return }
            activate(window)
        }
    }

    private static func activate(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        if !window.isKeyWindow {
            window.makeKeyAndOrderFront(nil)
        }
    }

    private static func settingsWindow() -> NSWindow? {
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "com.apple.SwiftUI.Settings" }) {
            return window
        }
        return NSApp.windows.first { window in
            window.isVisible
                && window.level == .normal
                && window.styleMask.contains(.titled)
                && !(window is NSPanel)
        }
    }
}
