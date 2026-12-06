# Flutter Phase 4: Tools and AI

**Goal:** Every page of the web's "Lainnya" menu works on mobile, with the same records, checks and wording, so the web and the Flutter app stay at parity.

**Source of truth:** `src/Money.jsx`, `src/Tools.jsx`, `src/Import.jsx`, `src/quotes.js`, `src/ai.js`, `src/ChatBubble.jsx`. Strings are copied from `src/i18n.js` with the same keys. A nested object becomes one key per entry, for example `periods.week` becomes `periods_week`.

**Rules:**
- No change to the server or to the record shapes. Mobile writes exactly what the web writes.
- A tool page appears in the mobile Lainnya menu (`hubNav` in `home_shell.dart`) only once it works there. The groups follow `NAV` in `src/App.jsx`.

## Split

| PR | Scope | Status |
|---|---|---|
| 4a | Lainnya menu groups. Anggaran, Tujuan (with Setor), Hutang piutang (with payments), Berulang (with the pause switch), Aturan otomatis. Shared tool-page widgets in `ui/tool_page.dart`; `goalSaved` and `debtPaid` added to `logic.dart`. | PR #22 |
| 4b | Portofolio with live quotes (`quotes.js`: Yahoo chart and search), Split bill, Kalkulator KPR, Kalkulator PPh 21. `data/tools.dart` (splitTotals, kpr, pph21) and `data/quotes.dart` (Yahoo straight from the phone). Reading a receipt in the split bill waits for 4d. | PR #23 |
| 4c | Impor CSV/XLSX, Cadangan (backup and restore with the same JSON v3 file, through the share sheet and file picker), receipt photos in the bill editor. `data/import.dart`, `data/backup.dart`, `data/photos.dart`, `data/files.dart`, `data/receipt_camera.dart`. | PR #24 |
| 4d | AI through the `ai` Edge Function: chat, ChatBubble on the Buku page, receipt scan, voice, category suggestions, monthly summary in Laporan, AI settings. `data/ai.dart`, `data/voice.dart`, `screens/chat_screen.dart`, `widgets/chat_bubble.dart`, `widgets/month_summary.dart`. | This PR |

## 4a notes

- **Budget:** one per category and period. Saving the same pair again updates the existing budget. The overall monthly budget keeps the id `budget-<bookId>`, which the ledger header reads. A custom period stores the start and end days at midnight.
- **Goal deposit:** a transfer bill with `goalId`. The goal's saved amount is in its account's currency. A deposit from an account in another currency is converted through the rates.
- **Debt payment:** never more than what is left. "Tandai lunas" (mark as paid off) pays the rest.
- **Recurring:**
  - `next` is the chosen day at 09:00, and `day` is its day of the month.
  - Saving runs the recurring runner.
  - Turning a paused schedule back on moves `next` past today (`nextAfter`).
- **Amounts on these pages are not masked** by the eye toggle, the same as `useMoney` on the web.

## 4b notes

- **Quotes** are fetched by the phone from Yahoo directly, as the web's Android/iOS app does through native networking, so there is no proxy and no Edge Function. `Quotes.instance` can be swapped in tests.
- **Portfolio:**
  - Prices refresh when the page opens, every minute while the app is in the foreground, and on Perbarui.
  - A live price is written to the record at most every five minutes (or right away on Perbarui) with `keepTime`, so a refresh never wins over an edit from another device.
  - A market code is checked against Yahoo before saving. When Yahoo is out of reach, the holding is saved anyway and its price follows later.
  - The P/L percentage sits on its own line under the amount, on both web and mobile. A third of a phone was too narrow for both, and the web cut the text short with an ellipsis.
- **Split bill:** an item with no one picked is shared by everyone. Taking out the last person of an item is ignored. The "baca struk" button (read a receipt with AI) arrives with 4d.

## 4c notes

- **Packages:** `file_picker` (pick a file), `share_plus` (save or send a file, the phone's download), `archive` + `xml` (read .xlsx), `image_picker` (receipt photos). iOS gets camera and photo-library usage strings in `Info.plist`.
- **Import:**
  - Same rules as the web: header detection, bank debit/credit layouts, headerless rows, and spreadsheet serial dates.
  - A possible duplicate (same day, type and amount as a saved bill) starts unticked.
  - A broken .xlsx reports "File tidak bisa dibaca" (the file cannot be read), as on the web.
  - Asking AI for the category of guessed rows arrives with 4d. Until then those rows keep the default category, as on the web when AI fails.
- **Backup:** the same version 3 JSON as the web (records, the six settings, photos as data URLs), so a backup moves between web and phone. A restore stamps changed records with the current time, so they win over later edits, then syncs.
- **Photos:**
  - Taken with the camera (or the photo library when there is none), at most 1280 px, JPEG quality 70.
  - Kept as data URLs in files under the app's support folder, never synced.
  - `hasPhoto` changes only when the photo is changed in the editor, on web and mobile alike. Before, editing a bill on a device without its photo cleared the flag everywhere.

## 4d notes

- **AI client** (`data/ai.dart`):
  - Calls the same `ai` Edge Function as the web with `{task, payload}` and the user's token. It reads `ok`, `result`, `error` and `remaining`.
  - The error codes map to the same `aiErr` strings.
  - Every caller keeps the web's fallback: keyword rules in the chat and in voice entry, and the default category in import.
- **Per-device settings:** the AI switch (`aiOff`) and the chat history (`chat`, the last 60 messages) are settings that never sync, like the web's localStorage. Resetting the local data clears them too. (On the web, "erase all" keeps the AI switch.)
- **Chat:**
  - Sentences go to `parse` and become proposals to Simpan, Ubah or Abaikan, or "Simpan semua".
  - Questions go to `ask`.
  - When AI is unavailable, keywords make a proposal and the reason is shown.
- **Chat bubble:** on the Buku page. It unfolds once per app session after 1.2 s and folds again after 6 s. With AI off it offers only "Ada yang ingin ditanyakan?".
- **Bill editor:**
  - Category suggestions 600 ms after typing, when no rule matched and no category was picked by hand.
  - "Baca struk" on the receipt photo fills in the total, the merchant, the date and the category.
  - A microphone chip for voice entry (`speech_to_text`), parsed with the same rules as the web. Microphone and speech permissions were added for Android and iOS.
  - The keypad area scrolls on short screens instead of overflowing.
- **Import:** guessed rows ask AI for their category, 50 at a time, and show "kategori dari AI" (category from AI).
- **Split bill:** "Baca struk" takes a photo and adds the receipt's items. Service and tax become percentages.
- **Laporan:** the monthly summary card (stored per month in `ai_summaries`). It shows only for a month, and only while AI is on.
- **Pengaturan:** the AI section has the switch, the allowance left today, and what each feature sends.
- **Android:** the main manifest now asks for `INTERNET`. Before, only debug and profile builds had it, so a release build could not sync.
