import AppKit
import CloudKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

@main
struct StashApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var app
    static let repo = URL(string: "https://github.com/Shahidzbi4213/Stash")!

    var body: some Scene {
        MenuBarExtra {
            MenuContent(store: app.store, openHistory: { app.panel.show() },
                        openSettings: { app.showSettings() })
        } label: {
            Image(systemName: app.store.isPaused ? "pause.circle"
                : app.store.stackActive ? "square.stack.3d.up" : "list.clipboard")
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = ClipStore()
    lazy var panel = HistoryPanel(store: store)

    private lazy var settingsWindow: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(cloud: store.cloud)))
        window.title = "Stash Settings"
        window.styleMask = [.titled, .closable]
        window.level = .floating
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }()

    func showSettings() {
        NSApp.activate()
        settingsWindow.makeKeyAndOrderFront(nil)
    }

    @objc nonisolated private func accountChanged() {
        Task { @MainActor in
            if store.cloud.enabled { store.cloud.disable(message: "Apple Account changed. Turn sync on again.") }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(self, selector: #selector(accountChanged),
                                               name: .CKAccountChanged, object: nil)
        store.start()
        HotKeys.register(keyCode: kVK_ANSI_V, modifiers: optionKey) { [weak self] in self?.panel.toggle() }
        HotKeys.register(keyCode: kVK_ANSI_V, modifiers: optionKey | shiftKey) { [weak self] in self?.store.toggleStack() }
        Paster.isTrusted(prompt: true)
        // Open at login by default, once; after that the Settings toggle decides.
        if !UserDefaults.standard.bool(forKey: "loginItemSet") {
            LoginItem.set(true)
            UserDefaults.standard.set(true, forKey: "loginItemSet")
        }

        // Paste Stack: after each Command V the user presses, load the next item.
        NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  event.cgEvent?.getIntegerValueField(.eventSourceUserData) != Paster.tag,
                  event.keyCode == Paster.currentPasteKey() else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))  // let the target app read the pasteboard first
                self?.store.didPaste()
            }
        }
    }
}

struct MenuContent: View {
    let store: ClipStore
    let openHistory: () -> Void
    let openSettings: () -> Void

    var body: some View {
        Button("Open History", action: openHistory)
            .keyboardShortcut("v", modifiers: .option)
        Button(store.stackActive ? "Stop Paste Stack (\(store.stack.count) to paste)" : "Start Paste Stack") {
            store.toggleStack()
        }
        .keyboardShortcut("v", modifiers: [.option, .shift])
        Button(store.isPaused ? "Resume" : "Pause for 10 Minutes") { store.togglePause() }
        Divider()
        Button("Clear History…") {
            let alert = NSAlert()
            alert.messageText = "Clear your clipboard history?"
            alert.informativeText = "Pinned items and iCloud cards stay. This can't be undone."
            alert.addButton(withTitle: "Clear History")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn { store.clearHistory() }
        }
        Button("Settings…", action: openSettings)
            .keyboardShortcut(",")
        Link("Stash on GitHub", destination: StashApp.repo)
        Divider()
        Button("Quit Stash") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

struct SettingsView: View {
    let cloud: CloudSync
    @State private var confirmingDisable = false
    @AppStorage("skipSecrets") private var skipSecrets = true
    @AppStorage("expireCodes") private var expireCodes = true
    @AppStorage("ignoredApps") private var ignoredApps = "1Password, Keychain Access, Passwords"
    @AppStorage("historyLimit") private var historyLimit = 200
    @AppStorage("pastePlain") private var pastePlain = false
    @State private var trusted = Paster.isTrusted(prompt: false)
    @State private var openAtLogin = LoginItem.isOn

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open Stash when you log in", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { LoginItem.set(openAtLogin); openAtLogin = LoginItem.isOn }
                Toggle("Paste as plain text", isOn: $pastePlain)
            }
            Section("Privacy") {
                Toggle("Skip passwords from password managers", isOn: $skipSecrets)
                Toggle("Remove one-time codes after 2 minutes", isOn: $expireCodes)
                TextField("Never save from these apps", text: $ignoredApps,
                          prompt: Text("App names, separated by commas"))
                if CloudSync.available {
                    Text("Exclusions apply on this Mac. They don’t remove earlier iCloud uploads.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle("Sync selected cards with iCloud", isOn: Binding(get: { cloud.enabled }, set: { on in
                        if on { cloud.enable() } else { confirmingDisable = true }
                    }))
                    .disabled(!cloud.enabled && cloud.storageError != nil)
                    .alert("Turn off iCloud sync on this Mac?", isPresented: $confirmingDisable) {
                        Button("Turn Off", role: .destructive) { cloud.disable() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This removes cached iCloud cards and unsent uploads here. Local history and iCloud records stay. Pending deletions resume when you turn sync back on with the same account.")
                    }
                    Text(cloud.status ?? "Right-click new text cards to review and sync them. Existing history stays local.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Toggle("Sync selected cards with iCloud", isOn: .constant(false)).disabled(true)
                    Text("This build doesn’t include iCloud access.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("History") {
                Picker("Keep history for", selection: $historyLimit) {
                    ForEach([50, 100, 200, 500], id: \.self) { Text("\($0) items") }
                }
                LabeledContent("Shortcuts", value: "⌥V history · ⌥⇧V Paste Stack")
            }
            Section("Pasting") {
                LabeledContent("Accessibility") {
                    if trusted {
                        Text("Allowed").foregroundStyle(.secondary)
                    } else {
                        Button("Allow in System Settings…") { Paster.openAccessibilitySettings() }
                    }
                }
                Text("Stash needs Accessibility to paste for you. Without it, picking an item copies it and you press ⌘V yourself.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
                LabeledContent("Source code") { Link("github.com/Shahidzbi4213/Stash", destination: StashApp.repo) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 560)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            trusted = Paster.isTrusted(prompt: false)
            openAtLogin = LoginItem.isOn
        }
    }
}

/// Opens Stash at login, like any app listed in System Settings › General › Login Items.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Stash: could not change the login item: \(error)")
        }
    }
}
