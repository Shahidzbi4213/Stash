<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Stash app icon">
</p>

<h1 align="center">Stash</h1>

<p align="center">
  <strong>Your Mac forgets everything you copy. Stash doesn't.</strong><br>
  A small, private clipboard history for macOS that lives in the menu bar.<br>
  Press <kbd>⌥</kbd> <kbd>V</kbd>, pick a card, and it's pasted.
</p>

<p align="center">
  <a href="https://github.com/Shahidzbi4213/Stash/releases/latest"><strong>Download for macOS 14+</strong></a>
  ·
  Like Stash? Click <strong>Star</strong> at the top of this page.
</p>

<p align="center">
  <img src="docs/panel-dark.png" width="360" alt="The Stash panel in dark mode, showing copied text, a link, an image, a color and a shell command as cards">
  &nbsp;&nbsp;
  <img src="docs/panel-light.png" width="360" alt="The Stash panel in light mode">
</p>

## Why

macOS keeps one copied item at a time, so every copy wipes the last one. Windows has had <kbd>Win</kbd> <kbd>V</kbd> since 2018. Mac clipboard tools tend to be either tiny lists with no smarts or big apps with a subscription. Stash aims for the middle: as simple as <kbd>Win</kbd> <kbd>V</kbd>, with a few ideas that make it more useful.

## Features

- **⌥V opens your history** near the text cursor, over whatever app you're in. Every copy is a card: click it (or press <kbd>↩</kbd>, or <kbd>⌘</kbd><kbd>1</kbd>–<kbd>9</kbd>) to paste it where you were typing. The copy button on a card only copies it.
- **Search** across everything you copied, including the app it came from. The panel fits what you have, and before your first copy it is just a small note.
- **Knows what you copied.** Links show in blue, colors as a swatch, code in monospace, images as a preview.
- **Finder files** stay together as one card. Stash saves references to the originals. If a file moves or disappears, copy the selection again in Finder.
- **Pin** a card to keep it forever, at the top.
- **Paste Stack** (<kbd>⌥</kbd><kbd>⇧</kbd><kbd>V</kbd>). Copy a name, an email and an address, then press <kbd>⌘</kbd><kbd>V</kbd> three times to fill a form in order. The stack turns itself off when it's empty.
- **Private by default.**
  - Skips anything a password manager marks as secret.
  - Removes one-time codes (6–8 digits) after 2 minutes.
  - Never saves from apps you list (1Password, Keychain Access and Passwords to start).
  - By default everything stays on your Mac in `~/Library/Application Support/Stash/history.plist`.
- **Optional iCloud sync** in [iCloud-enabled builds](#build-with-icloud). Choose which new text cards to share across your Macs. Sync starts off on every Mac.
- **Pause for 10 minutes** from the menu bar before you copy something sensitive.
- **Settings** opens in a reusable floating window that comes to the front.
- **Opens at login**, with no Dock icon and no window to manage.

## Sync selected cards

In an iCloud-enabled build, turn on **Settings → Privacy → Sync selected cards with iCloud** on each Mac using the same Apple Account. After connecting, right-click a new text card and choose **Sync to My Macs…**. Check the entire text for passwords, tokens and private links before confirming. Stash can't detect every secret.

Read and search synced cards under **iCloud** in the ⌥V panel. Each upload creates a separate plain-text copy. No old history, Finder selections, images, formatting, source app names or pins are uploaded. Marked secrets and 6–8 digit codes stay ineligible even if you disable the local filters.

**Clear History** and local deletion leave iCloud cards alone. Use **Delete from iCloud and All Macs** on an iCloud card to remove that copy everywhere once each Mac connects. Turning off sync clears this Mac's iCloud cache and unsent additions. It keeps local history and cloud records. Pending deletions resume only with the same account. See the [sync design](docs/decisions/0001-icloud-sync.md) for details.

## Shortcuts

| Keys | Does |
| --- | --- |
| <kbd>⌥</kbd> <kbd>V</kbd> | Open or close the history |
| <kbd>↑</kbd> <kbd>↓</kbd> then <kbd>↩</kbd> | Choose a card and paste it |
| <kbd>⌘</kbd> <kbd>1</kbd>–<kbd>9</kbd> | Paste one of the first nine cards |
| <kbd>esc</kbd> | Close the history |
| <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>V</kbd> | Start or stop the Paste Stack |

Right-click a card to paste it as plain text, pin it or delete it.

## Install

**Download:** get the ZIP from the [latest release](https://github.com/Shahidzbi4213/Stash/releases/latest) (`Stash-1.2.zip`, local-only). Verify its SHA-256 against the release notes, unzip it and move **Stash.app** to Applications. If it isn't notarized, see [Apple's guidance for opening apps safely](https://support.apple.com/en-us/102445). Needs macOS 14 or later, on Apple silicon or Intel.

**Or build it yourself** with Xcode:

```bash
git clone https://github.com/Shahidzbi4213/Stash.git
cd Stash
./build.sh --install
```

This builds `Stash.app`, copies it to `/Applications` and opens it. Stash then appears in the menu bar and opens at every login. You can turn that off in Settings.

### Permissions

On first launch macOS asks for permission to let Stash control other apps. Stash uses it to press <kbd>⌘</kbd><kbd>V</kbd> for you, run the Paste Stack and locate the text cursor.

- **macOS 27.3 and later:** System Settings › Privacy & Security › System & App Protection Override.
- **Earlier versions:** System Settings › Privacy & Security › Accessibility.

If you prefer not to grant this permission, picking a card only copies it, and you paste with <kbd>⌘</kbd><kbd>V</kbd> yourself. See [Apple's permission guidance](https://support.apple.com/en-us/149699) for more about choosing access.

`build.sh` uses an available Apple Development or Developer ID Application signing identity, otherwise it signs ad hoc. You may need to grant app-control permission again after rebuilding or changing signing identities.

## Build from source

```bash
./build.sh           # builds universal build/Stash.app (arm64 + x86_64)
swift test           # runs the tests
```

The code is plain Swift with SwiftUI and AppKit, built with Swift Package Manager and no dependencies.

| File | What's in it |
| --- | --- |
| `Sources/Stash/ClipStore.swift` | Watches the clipboard, privacy rules, history on disk, Paste Stack |
| `Sources/Stash/CloudHistory.swift`, `CloudSync.swift` | Reviewed snapshots, deletion conflicts, account checks and CloudKit transfers |
| `Sources/Stash/HistoryPanel.swift` | The ⌥V panel and its cards |
| `Sources/Stash/HistoryPlacement.swift` | Caret positioning and pointer fallback |
| `Sources/Stash/StashApp.swift` | Menu bar, Settings, open at login |
| `Sources/Stash/System.swift` | Global shortcuts and pasting |
| `Sources/Stash/Clip.swift` | A copied item and how it's recognized (link, color, code…) |
| `tools/make-icon.swift` | Draws the app icon into `Resources/AppIcon.icns` |

### Build with iCloud

The default build and the v1.2 download are local-only. To sign a sync build, enable CloudKit and push notifications for the macOS App ID `com.smartech.stash`, associate the container `iCloud.com.smartech.stash`, and use a matching [provisioning profile](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles) and certificate.

```bash
STASH_ICLOUD_PROFILE=/path/to/Stash.provisionprofile \
STASH_SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./build.sh
```

Use the same CloudKit environment on both Macs. In CloudKit Console, configure record type `StashCard` with `text` (Encrypted String) and `deleted` (Int64). Test both uploads and deletions in development, then [deploy the schema](https://developer.apple.com/documentation/cloudkit/encrypting-user-data) before distributing a production build. Run the [two-Mac checks](docs/decisions/0001-icloud-sync.md#checks-before-release) before release.

## Known limits

- History opens at the pointer when the app doesn’t expose a usable cursor position.
- Automatic paste follows the active keyboard layout. If Stash can’t identify Command-V, use the target app’s Paste menu. The global Option-V shortcuts still use the physical US V key.
- iCloud sync requires a provisioned build. The switch is disabled in local-only builds.

## License

MIT. See [LICENSE](LICENSE).
