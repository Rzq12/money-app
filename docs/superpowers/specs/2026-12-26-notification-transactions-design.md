# Transactions from phone notifications (Android) — design

**Intent.** Bank and e-wallet apps already announce every payment. Kasku+ reads those notifications and offers to record them, so the user does not type them in.

**Agreed with the user (2026-12-26)**

- Mobile only; the web app does not get this. It is the one exception to the parity rule.
- Every transaction is confirmed by the user; nothing is recorded by itself.
- The question is asked in a notification from Kasku+ with two buttons, **Tambahkan** and **Tidak**, so the app does not have to be opened. Unanswered ones also wait in a list inside the app.

**Behaviour**

- Lainnya → Notifikasi transaksi. Off until switched on; needs Android's notification access, and (Android 13+) permission to show notifications. An APK installed outside the Play Store may first need "Allow restricted settings"; the page explains it.
- Only apps the user picks are read. Each is linked to one IDR account.
- From the text: the amount (only one written with Rp/IDR; balances, fees and limits are passed over), expense or income, the merchant or person as the note, and the notification's time. The category follows the user's auto rules, then a category name in the note, then the fallback category.
- Skipped: one-time codes, failed, cancelled or waiting payments, promos, bill reminders, anything without a direction. The same text from the same app within two minutes counts once.
- Tapping the notification's body opens the review list; tapping a row there opens the record form filled in.
- **Tambahkan** with the app closed is kept in a queue and enters the ledger (and syncs) the next time the app opens; with the app running it enters at once.
- Text stays on the phone (no-backup storage), is not sent to AI, and is deleted once the user answers. Signing out, or another account signing in, clears the queue and the settings.

**Limits.** iOS does not let an app read other apps' notifications, so the page is hidden there. A top-up seen by both apps (bank and e-wallet) is asked twice. Transfers between own accounts are not detected as transfers. Bank wording varies and changes; the parser is general, not per bank.

**Approaches**

1. *Kotlin catches, Dart parses in a short-lived background engine* (chosen). Parsing is in the app's own language, reuses the category rules, and is covered by `flutter test`.
2. *Everything in Kotlin.* No engine start, but it duplicates money and rule logic outside the Flutter code and its tests.
3. *A pub.dev listener plugin.* Less native code, but delivery with the app closed and the action buttons would still be ours to build.

The background engine only reads the ledger files. The app's own engine is their only writer, so the two never overwrite each other; that is why an answer given while the app is closed is queued.
