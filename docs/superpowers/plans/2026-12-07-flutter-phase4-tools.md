# Flutter Phase 4: Tools and AI

**Goal:** Every page of the web's "Lainnya" menu works on mobile, with the same records, checks and wording, so the web and the Flutter app stay at parity.

**Source of truth:** `src/Money.jsx`, `src/Tools.jsx`, `src/Import.jsx`, `src/quotes.js`, `src/ai.js`, `src/ChatBubble.jsx`. Strings are copied from `src/i18n.js` with the same keys. A nested object becomes one key per entry, for example `periods.week` becomes `periods_week`.

**Rules:**
- No change to the server or to the record shapes. Mobile writes exactly what the web writes.
- A tool page appears in the mobile Lainnya menu (`hubNav` in `home_shell.dart`) only once it works there. The groups follow `NAV` in `src/App.jsx`.

## Split

| PR | Scope | Status |
|---|---|---|
| 4a | Lainnya menu groups. Anggaran, Tujuan (with Setor), Hutang piutang (with payments), Berulang (with the pause switch), Aturan otomatis. Shared tool-page widgets in `ui/tool_page.dart`; `goalSaved` and `debtPaid` added to `logic.dart`. | This PR |
| 4b | Portofolio with live quotes (`quotes.js`: Yahoo chart and search), Split bill, Kalkulator KPR, Kalkulator PPh 21 | Next |
| 4c | Impor CSV/XLSX, Cadangan (backup and restore with the same JSON v3 file, through the share sheet and file picker), receipt photos in the bill editor | Later |
| 4d | AI through the `ai` Edge Function: chat, ChatBubble on the Buku page, receipt scan, voice, category suggestions, monthly summary in Laporan, AI settings | Later |

## 4a notes

- **Budget:** one per category and period. Saving the same pair again updates the existing budget. The overall monthly budget keeps the id `budget-<bookId>`, which the ledger header reads. A custom period stores the start and end days at midnight.
- **Goal deposit:** a transfer bill with `goalId`. The goal's saved amount is in its account's currency. A deposit from an account in another currency is converted through the rates.
- **Debt payment:** never more than what is left. "Tandai lunas" (mark as paid off) pays the rest.
- **Recurring:**
  - `next` is the chosen day at 09:00, and `day` is its day of the month.
  - Saving runs the recurring runner.
  - Turning a paused schedule back on moves `next` past today (`nextAfter`).
- **Amounts on these pages are not masked** by the eye toggle, the same as `useMoney` on the web.
