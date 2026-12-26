# Transactions from notifications — implementation plan

**Goal:** offer bank and e-wallet notifications as transactions, answered from a Kasku+ notification.
**Spec:** [design](../specs/2026-12-26-notification-transactions-design.md)
**Constraints:** Android only; no new packages; Kotlin only where Android requires it; strings in id and en.

- [x] **1. Parser** — `mobile/lib/data/notif.dart`, `mobile/test/data/notif_test.dart`
  - `parseNotif({title, text, app}) → ({String type, double amount, String note})?`
  - `parseItem(Rec item, records, settings, accountId) → Rec?` adds type, amount, note, accountId, categoryId and the notification's words
  - `billOf(Rec item, records, settings) → Rec` with the item's id as the bill id, so applying twice records once
- [x] **2. Android side** — `NotifStore.kt` (settings and queue), `NotifService.kt` (listener), `NotifParser.kt` (background engine), `NotifNotice.kt` (notification, buttons), `MainActivity.kt` (channel `kasku/notif`), manifest; Dart entry `notifMain` in `main.dart`
- [x] **3. App side** — `mobile/lib/data/notif_reader.dart` (channel, queue, apply), `mobile/lib/screens/notif_screen.dart`, a draft in the bill editor, the hub row, clearing on sign-out; `mobile/test/screens/notif_test.dart`
- [x] **4. Check** — `flutter analyze`, `flutter test`, debug and release APK, a run on the emulator with posted notifications
- [x] **5. Docs** — `docs/PARITY.md`, `mobile/README.md`

**Review focus:** "terima kasih" is not income; a genuine payment that ends with an OTP warning or a promo line is kept; a balance is never taken as the amount; an answer given twice records once; a linked account deleted later falls back to a live one.
