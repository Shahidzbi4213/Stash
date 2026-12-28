import AppKit
import SwiftUI

private final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }  // Esc closes, even with nothing focused
}

/// The Option-V panel. It floats over the current app without taking focus from it,
/// so Command V lands back where the user was typing. It grows and shrinks with its content.
@MainActor
final class HistoryPanel: NSObject, NSWindowDelegate {
    private let store: ClipStore
    private var placement: HistoryPlacement?
    private lazy var panel: Panel = {
        let p = Panel(contentRect: NSRect(x: 0, y: 0, width: HistoryView.width, height: 120),
                      styleMask: [.borderless, .nonactivatingPanel],
                      backing: .buffered, defer: false)
        p.isOpaque = false
        p.hasShadow = true
        p.backgroundColor = .clear
        p.isFloatingPanel = true
        p.level = .popUpMenu
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.delegate = self
        return p
    }()

    init(store: ClipStore) { self.store = store }

    func toggle() { panel.isVisible ? close() : show() }

    func show() {
        placement = HistoryPlacement.current()
        store.cloud.refresh()
        let host = NSHostingController(rootView: HistoryView(
            store: store,
            paste: { [weak self] clip, plain in self?.paste(clip, plain: plain) },
            close: { [weak self] in self?.close() }))
        host.sizingOptions = .preferredContentSize
        panel.contentViewController = host
        place()
        panel.makeKeyAndOrderFront(nil)
    }

    func close() { panel.orderOut(nil) }

    func windowDidResignKey(_ notification: Notification) { close() }

    /// Keep the panel near the original target as search results change its height.
    func windowDidResize(_ notification: Notification) {
        place()
        panel.invalidateShadow()  // the shadow follows the rounded corners
    }

    private func place() {
        guard let topLeft = placement?.topLeft(for: panel.frame.size) else { return }
        if panel.frame.minX != topLeft.x || panel.frame.maxY != topLeft.y {
            panel.setFrameTopLeftPoint(topLeft)
        }
    }

    private func paste(_ clip: Clip, plain: Bool) {
        guard store.select(clip, plain: plain) else { return }
        close()
        // Without Accessibility the item is still on the clipboard, ready for the user's own Command V.
        guard Paster.isTrusted(prompt: true) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { Paster.commandV() }
    }
}

/// A slim search line, then one card per copy: click a card to paste it, or use its copy button.
struct HistoryView: View {
    let store: ClipStore
    let paste: (Clip, Bool) -> Void
    let close: () -> Void

    @State private var query = ""
    @State private var selection = 0
    @State private var copied: UUID?
    @State private var listHeight: CGFloat = 0
    @AppStorage("pastePlain") private var plain = false
    @FocusState private var searchFocused: Bool

    static let width: CGFloat = 360
    static let maxHeight: CGFloat = 440
    static let accent = Color(red: 0.04, green: 0.36, blue: 0.76)  // #0A5CC2

    var body: some View {
        Group {
            if store.clips.isEmpty && !store.cloud.enabled { emptyState } else { history }
        }
        .frame(width: Self.width)
        .background(MenuMaterial())
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .tint(Self.accent)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.on.clipboard").font(.system(size: 22)).foregroundStyle(.tertiary)
            Text("Nothing copied yet").font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .frame(height: 120)
        .frame(maxWidth: .infinity)
    }

    private var history: some View {
        let local = store.filtered(query)
        let search = query.trimmingCharacters(in: .whitespaces)
        let items = local + store.cloud.cards.filter { $0.matches(search) }
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.tertiary)
                TextField("Search", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searchFocused)
                    .accessibilityLabel("Search clipboard")
                    .onSubmit { if items.indices.contains(selection) { paste(items[selection], plain) } }
                    .onKeyPress(.downArrow) { selection = min(selection + 1, max(0, items.count - 1)); return .handled }
                    .onKeyPress(.upArrow) { selection = max(selection - 1, 0); return .handled }
                    .onKeyPress(.escape) { close(); return .handled }
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            Divider().opacity(0.5)

            if let status = store.cloud.status {
                Text(status).font(.caption).foregroundStyle(.secondary).padding(.top, 5)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, clip in
                            if store.cloud.enabled && i == 0 && !local.isEmpty { heading("On This Mac") }
                            if i == local.count { heading("iCloud") }
                            card(clip, index: i, cloud: i >= local.count).id(clip.id)
                        }
                        if items.isEmpty {
                            Text(query.isEmpty ? "Nothing copied yet" : "No matches").font(.system(size: 12)).foregroundStyle(.tertiary).padding(.vertical, 24)
                        }
                    }
                    .padding(8)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                }
                .frame(height: min(listHeight, Self.maxHeight - 31))
                .onChange(of: selection) {
                    if items.indices.contains(selection) { proxy.scrollTo(items[selection].id) }
                }
            }
        }
        .onChange(of: items.count) { selection = min(selection, max(items.count - 1, 0)) }
        .onChange(of: query) { selection = 0 }
        .onAppear { searchFocused = true }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.caption.bold()).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
    }

    private func card(_ clip: Clip, index: Int, cloud: Bool) -> some View {
        let selected = index == selection
        return HStack(spacing: 2) {
            Button { paste(clip, plain) } label: {
                content(clip)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 10).padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(NumberShortcut(index: index))
            .accessibilityLabel("Paste \(clip.title)")

            if cloud {
                Image(systemName: "icloud").foregroundStyle(.secondary).accessibilityLabel("iCloud")
            } else if clip.pinned || selected {
                iconButton(clip.pinned ? "pin.fill" : "pin", label: clip.pinned ? "Unpin" : "Pin") { store.togglePin(clip) }
                    .foregroundStyle(clip.pinned ? AnyShapeStyle(Self.accent) : AnyShapeStyle(.secondary))
            }
            iconButton(copied == clip.id ? "checkmark" : "doc.on.doc", label: "Copy") {
                guard store.select(clip, plain: plain) else { return }
                copied = clip.id
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { close() }
            }
            .foregroundStyle(copied == clip.id ? AnyShapeStyle(Self.accent) : selected ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tertiary))
            .padding(.trailing, 6)
        }
        .background(RoundedRectangle(cornerRadius: 10)
            .fill(selected ? AnyShapeStyle(Self.accent.opacity(0.18)) : AnyShapeStyle(Color.primary.opacity(0.04))))
        .onHover { if $0 { selection = index } }
        .contextMenu {
            Button("Paste") { paste(clip, false) }
            Button("Paste as Plain Text") { paste(clip, true) }.disabled(clip.text == nil)
            if cloud {
                Button("Delete from iCloud and All Macs", role: .destructive) { store.cloud.delete(clip) }
            } else {
                Button(clip.pinned ? "Unpin" : "Pin") { store.togglePin(clip) }
                if store.cloud.canUpload(clip) {
                    Button("Sync to My Macs…") { review(clip) }
                }
                Divider()
                Button(store.cloud.enabled ? "Delete from This Mac" : "Delete") { store.delete(clip) }
            }
        }
    }

    private func review(_ clip: Clip) {
        guard let text = clip.text else { return }
        close()
        let alert = NSAlert()
        alert.messageText = "Sync this text to your Macs?"
        alert.informativeText = "Review the full text for passwords, private links and other secrets. A separate plain-text copy stays in iCloud until you delete it there."
        let scroll = NSTextView.scrollableTextView()
        scroll.frame.size = NSSize(width: 380, height: 180)
        guard let preview = scroll.documentView as? NSTextView else { return }
        preview.isEditable = false
        preview.string = text
        alert.accessoryView = scroll
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Sync to My Macs")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn, store.clips.contains(where: { $0.id == clip.id }) {
            store.cloud.upload(clip)
        }
    }

    @ViewBuilder
    private func content(_ clip: Clip) -> some View {
        switch clip.kind {
        case .files:
            VStack(alignment: .leading, spacing: 2) {
                Label(clip.title, systemImage: "doc").font(.system(size: 13)).lineLimit(2)
                if store.unavailableID == clip.id {
                    Text("File unavailable. Copy it again in Finder.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        case .image:
            if let image = Thumbnails.image(for: clip) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 72, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        case .color:
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 5).fill(Color(hex: clip.title) ?? .clear)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
                    .frame(width: 18, height: 18)
                Text(clip.title).font(.system(size: 12, design: .monospaced))
            }
        case .code:
            Text(clip.preview).font(.system(size: 12, design: .monospaced)).lineLimit(4)
        case .link, .text:
            Text(clip.preview).font(.system(size: 13)).lineLimit(clip.kind == .link ? 2 : 3)
        }
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12)).frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The translucent material macOS uses for menus.
private struct MenuMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.masksToBounds = true
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Command 1–9 pastes the matching card.
private struct NumberShortcut: ViewModifier {
    let index: Int
    func body(content: Content) -> some View {
        if index < 9 {
            content.keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
        } else {
            content
        }
    }
}

@MainActor
enum Thumbnails {
    private static let cache = NSCache<NSUUID, NSImage>()
    static func image(for clip: Clip) -> NSImage? {
        guard let data = clip.image else { return nil }
        if let hit = cache.object(forKey: clip.id as NSUUID) { return hit }
        let image = NSImage(data: data)
        if let image { cache.setObject(image, forKey: clip.id as NSUUID) }
        return image
    }
}

extension Color {
    init?(hex: String) {
        var digits = String(hex.dropFirst())
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        guard digits.count >= 6, let v = UInt64(digits.prefix(6), radix: 16) else { return nil }
        self.init(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
