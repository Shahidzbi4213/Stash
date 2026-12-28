# ADR-001 · Sync selected clipboard cards across Macs

**Implemented · live verification pending** · 2026-12-28 · [Issue #4](https://github.com/Shahidzbi4213/Stash/issues/4)

Stash keeps history local by default. People can choose individual text cards
to sync in a [provisioned build](../../README.md#build-with-icloud). A copied password can look like ordinary
text, and a link can contain a sign-in token. Automatically uploading every
copy would send those secrets before the user could review them.

## How it works

1. Turn on **Sync selected cards with iCloud** in Settings → Privacy on each
   Mac using the same Apple Account. The switch defaults to off on every Mac.
   While off, Stash makes no CloudKit requests and queues no copies. Enabling
   it downloads existing iCloud cards and leaves local history untouched.
2. Right-click an eligible new card, choose **Sync to My Macs…**, review the
   full plain text, then confirm. Warn that unmarked secrets can slip through.
   Pinning, copying again and pasting never grant permission to upload.
3. Find synced cards in a separate **iCloud** section of the searchable ⌥V
   panel. Show pending changes and failures there. Receiving a card must never
   change the system clipboard, add to Paste Stack or trigger another upload.

## Which cards qualify?

| At capture on the sending Mac | Sync policy |
| --- | --- |
| New text, link, color or code captured while enabled | Offer the action for the plain string only. Recompute the kind on receipt. |
| Capture paused, source unknown or on this Mac's ignored list, or any `ClipStore.secretTypes` marker present | Never eligible, even if local password skipping is off. |
| Expiring clip or trimmed text matching `Classifier.isOneTimeCode` (6–8 digits) | Never eligible, even with expiry disabled or after pinning. |
| Old history, copies made while off, images and files | Never eligible. Keep RTF, source app, pins, usage dates and Paste Stack state local. |

Record eligibility locally in [ClipStore](../../Sources/Stash/ClipStore.swift)
when reading the pasteboard. Missing evidence means ineligible. Pasteboard
markers disappear after capture and `togglePin` clears `expires`. Never infer
eligibility from a saved [Clip](../../Sources/Stash/Clip.swift) or transfer it
between equal strings. Recheck exclusions and code detection before sending,
including retries. Drop newly blocked uploads. Exclusions apply on the sending
Mac and don't recall earlier uploads. Explain this beside the ignored-app list.
The frontmost app is only an estimate of the source, another reason to require
review. Never log clipboard contents or use them in record names.

## What deletion means

Each confirmed upload creates an independent snapshot. Label the two copies
clearly so users know which one they are removing.

| Action | Result |
| --- | --- |
| Delete a local card, clear local history or reach the local history limit | Affect this Mac only. Clear and trim still preserve pins. The confirmation says iCloud cards remain. |
| **Delete from iCloud and All Macs** on a synced card | Hide it immediately. Remove its text from iCloud and every participating Mac on the next successful sync. Independent local copies and text already pasted elsewhere remain. |
| Turn sync off | Stop transfers, discard unsent additions and remove the local iCloud cache. Keep local history and cloud records. Warn about pending deletions and resume them only on re-enabling for the same account. |
| Sign out or switch accounts | Disconnect and clear the cache as above. Require fresh consent. Never send pending changes to another account. |

Synced cards stay until explicitly deleted. An offline Mac may still display
a deleted card until it reconnects. Show deletion as pending until iCloud
acknowledges it, including after a restart.

## Storage and recovery

Keep `history.plist` local. Mirroring it through iCloud Drive would include
private fields and let one Mac's history limit overwrite another's choices.
Use a dedicated zone in the user's private CloudKit database with one random
UUID per snapshot. Store text in an [encrypted field](https://developer.apple.com/documentation/cloudkit/encrypting-user-data).
Keep search local. Persist [CKSyncEngine state](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5)
and pending operations per account. Require a provisioned build with CloudKit
and remote notifications. Keep local history usable without those capabilities
or when iCloud is unavailable.

The local cache and outgoing queue live in `history.icloud.plist` next to
local history. This file contains plain text. Only expose cards after checking
the Apple Account and matching this Mac’s consent. [CloudSync](../../Sources/Stash/CloudSync.swift)
[controls the sync schedule](https://developer.apple.com/documentation/cloudkit/cksyncengineconfiguration/automaticallysync)
to fetch before sending. Refresh on connection, opening the panel and edits,
then every two minutes while running, or after 30 seconds with queued changes.

On deletion, replace the record with a marker containing only its ID and a
deleted flag. Retain markers so a late upload retry cannot restore the text.
Fetch changes before replaying queued writes, use conditional saves and let
deletion win every conflict. A deliberate later upload gets a fresh UUID.
This costs one small record per deletion.

## Checks before release

- Start with existing pins on two Macs. Verify zero requests before consent,
  no backfill, and only the reviewed string arriving on the second Mac.
- Try a marked password with skipping off, a pinned code with expiry off and
  an app excluded while an upload waits offline. Verify no payload is sent.
- Disconnect one Mac, delete on the other, restart both and reconnect. Verify
  a stale retry cannot restore the card and unrelated local pins survive.
- Switch accounts with pending changes. Verify no previous cards appear or
  upload, and confirm local capture still works without iCloud.
