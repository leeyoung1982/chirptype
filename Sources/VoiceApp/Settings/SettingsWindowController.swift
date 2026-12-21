import AppKit
import Observation
import SwiftUI
import VoiceCore

enum SettingsTab: Hashable {
    case general
    case providers
    case modes
    case history
}

@MainActor
@Observable
private final class SettingsNavigationState {
    var selectedTab: SettingsTab = .general
}

struct SettingsRootView: View {
    let coordinator: VoiceSessionCoordinator
    let permissionManager: PermissionManager
    @Binding var selectedTab: SettingsTab

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selectedTab) {
                GeneralSettingsView(coordinator: coordinator, permissionManager: permissionManager)
                    .tabItem { Label("通用", systemImage: "gearshape") }
                    .tag(SettingsTab.general)

                ProvidersSettingsView(coordinator: coordinator)
                    .tabItem { Label("模型端点", systemImage: "network") }
                    .tag(SettingsTab.providers)

                ModesSettingsView(coordinator: coordinator)
                    .tabItem { Label("模式与词表", systemImage: "slider.horizontal.3") }
                    .tag(SettingsTab.modes)

                HistoryView(coordinator: coordinator)
                    .tabItem { Label("历史", systemImage: "clock") }
                    .tag(SettingsTab.history)
            }

            Divider()
            BrandFooterView()
        }
        .frame(minWidth: 740, minHeight: 580)
    }
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let coordinator: VoiceSessionCoordinator
    private let permissionManager: PermissionManager
    private let navigation = SettingsNavigationState()
    private var window: NSWindow?

    init(coordinator: VoiceSessionCoordinator, permissionManager: PermissionManager) {
        self.coordinator = coordinator
        self.permissionManager = permissionManager
        super.init()
    }

    func showOnboarding() {
        let view = OnboardingView(
            coordinator: coordinator,
            permissionManager: permissionManager
        ) { [weak self] in
            self?.showSettings(tab: .general)
        }
        present(title: "欢迎使用 ChirpType", view: view, size: NSSize(width: 700, height: 560))
    }

    func showSettings(tab: SettingsTab = .general) {
        navigation.selectedTab = tab
        let nav = navigation
        let view = SettingsRootView(
            coordinator: coordinator,
            permissionManager: permissionManager,
            selectedTab: Binding(
                get: { nav.selectedTab },
                set: { nav.selectedTab = $0 }
            )
        )
        present(title: "ChirpType 设置", view: view, size: NSSize(width: 760, height: 600))
    }

    func windowWillClose(_ notification: Notification) {
        permissionManager.setSettingsVisible(false)
    }

    private func present<Content: View>(title: String, view: Content, size: NSSize) {
        let hostingController = NSHostingController(rootView: view)
        if let existing = window {
            existing.title = title
            existing.contentViewController = hostingController
            existing.setContentSize(size)
            existing.makeKeyAndOrderFront(nil)
        } else {
            let newWindow = NSWindow(contentViewController: hostingController)
            newWindow.title = title
            newWindow.setContentSize(size)
            newWindow.center()
            newWindow.isReleasedWhenClosed = false
            newWindow.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            newWindow.delegate = self
            window = newWindow
            newWindow.makeKeyAndOrderFront(nil)
        }
        permissionManager.setSettingsVisible(true)
        NSApp.activate(ignoringOtherApps: true)
    }
}
