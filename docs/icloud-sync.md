# Proposal for opt-in iCloud history

Stash currently keeps history on the Mac. This proposal would let people choose individual cards to share across their own Macs. It would require two decisions before any clipboard content leaves a Mac.

1. Turn on **Sync selected cards with iCloud** in Settings on each Mac. Leave it off on first launch and after upgrades. Explain that other enabled Macs on the same Apple Account can read shared cards. Enabling sync downloads existing shared cards but uploads no local history.
2. On a newly copied card, choose **Sync this text**, review the exact plain text, and confirm. Show a cloud icon on shared cards and a pending indicator until iCloud acknowledges the change. Pinning a card never shares it.

## What can leave a Mac

Allow plain text, including links, colors and code, up to 64 KiB in UTF-8. Send only the text, a random ID and creation date. Keep formatting, images, Finder files and paths from file copies, source app names, pins, search history and Paste Stack state local. Receiving a card must never change the clipboard or advance the stack.

- At capture, record local eligibility separately from the card's expiration and pin state. Reject paused captures, excluded or unknown source apps, all secret pasteboard types recognized by Stash, and one-time codes even when local secret filtering or code expiration is disabled. Older cards without eligibility information stay local.
- Check eligibility again before queueing and sending. Cancel pending uploads from newly excluded apps. Exclusions apply on the capturing Mac. Explain that adding an exclusion cannot recall an earlier upload and offer to delete previously shared cards from that app using the local source mapping.
- App attribution uses the frontmost app and can be wrong. Unmarked passwords, tokens embedded in URLs and other secrets can look like ordinary text. Keep the confirmation step and warn users to review the text. Never put clipboard contents in logs, analytics or notifications.

## Deletion and offline use

**Delete everywhere** removes a shared card locally, queues its ID for deletion and removes it from other enabled Macs on their next successful sync, even if pinned there. Explain this before deleting. A pending share deleted before upload should be cancelled. An in-flight upload may require a follow-up deletion.

**Clear History** keeps local pins and previews how many unpinned shared cards will be deleted everywhere. Apply it to the IDs visible to the clearing Mac at confirmation, so unrelated offline additions survive. Automatic history trimming only evicts local copies. Keep a local list of evicted IDs to avoid downloading them again.

Use immutable records and replace deleted content with a deletion marker containing only its ID. Retain markers so a Mac returning after a long absence cannot restore deleted text. Fetch remote changes before replaying queued writes. Use conditional saves so a stale creation cannot overwrite a marker. Keep separate IDs for independent copies of identical text and never re-upload a downloaded card.

Turning sync off stops transfers, discards pending shares and removes downloaded copies while preserving locally captured cards. Warn about unsent deletions and offer to finish them before disconnecting. Provide a separate **Delete all iCloud cards** action with confirmation, including pins. Offline Macs retain copies until they reconnect. Deleting history cannot erase text already pasted into another app or copied to the system clipboard.

## Implementation and verification

Use a custom zone in the user's private CloudKit database with encrypted text fields. Keep the local history file outside iCloud Drive. Store the change token, pending operations and remote IDs durably per account. On account change, isolate the previous account's cache and queue, hide its cards and require fresh consent. On errors, keep local history usable and show pending changes with retry controls. Shipping requires a provisioned CloudKit container and a signed build with iCloud entitlements.

Before release, test on two Macs with a dedicated account. Verify zero CloudKit activity before opt-in, inspect outgoing records for forbidden fields, and exercise pinned codes, excluded apps and offline retries. Test a deletion against a stale upload, clear history with different pins, switch accounts, and reconnect after losing the change token. Confirm that no deleted card returns and no account receives another account's data.
