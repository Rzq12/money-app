# Flutter Phase 3: Core Money

Phase 3 of the [Flutter migration plan](2026-11-19-flutter-mobile-migration.md). It builds on Phase 2 ([design system](2026-12-07-flutter-phase2-design-system.md)). Goal: the everyday app, the same as the web's: the money logic, the full ledger, recording transactions, wallet and settings, reports, and the bottom navigation.

Parity rule: [`docs/PARITY.md`](../../PARITY.md). Rows done by this phase: 4, 5, 7, 8, 10, 11, 12, 13, plus the recurring runner of row 17.

The phase ships as four PRs. Each one leaves both apps working.

## 3a. Money logic and the full ledger
- `mobile/lib/data/logic.dart`, ported from `src/logic.js` with the same names and behaviour: `dayKeyOf`, `fromDateInput`, `hasRate`, `missingRates`, `billBase`, `rangeOf`, `budgetSpent`, `mainBudget`, `parseNumber`, `parseAmount`, `matchRule`, `fallbackCat`, `catByName`, `parseQuick`, `nextDate`, `nextAfter`, `runRecurring`. Tests carry the expectations of `tests/data.test.js`, `tests/fixes.test.js` and `tests/money.test.js`, including the bug ids.
- The recurring runner runs on start-up and after every sync, as on the web.
- Ledger screen like `src/Ledger.jsx`:
  - a hero with `PeriodNav` for the month, expense in large type, income and balance below, and the main budget's remainder with a progress bar;
  - the weekly pulse (`weeklyPulse`, same numbers and drawing rules);
  - `Segmented` Detail / Kalender: a day list with today / yesterday / weekday headings and day totals, or a month calendar with per-day totals and the selected day's transactions;
  - search in a sheet, with the same matching rules (`>1.000`, `<500`, amounts, notes, category, account, `#tag`);
  - all amounts follow the eye (`hideBalance`).
- New strings copied from `src/i18n.js`.

## 3b. Record a transaction
- `BillEditor` like `src/BillEditor.jsx`: expense / income / transfer, the amount keypad with sums, category grid, account (and to-account for transfers, with the rate rule), date, note, tags, member, delete. Opened from the record button and by tapping a row. Photos, receipt scan and voice come in Phase 4 with the AI.

## 3c. Wallet, settings and navigation
- Bottom navigation: Buku, Laporan, Catat (accent button), Dompet, Lainnya. Lainnya opens the Hub. Tools that are not ported yet are left out of the Hub until Phase 4 brings them. Laporan joins the bar in 3d with the reports page, so no tab opens an empty page.
- Dompet: the account cards page with `AccountEditor` (type, name, starting balance, currency, note, icon or logo, colour, delete with the same rules), and edit from the account screen.
- Settings: language, main currency, accent and dark mode, ledgers / categories / members lists, exchange rates, reset. Also the account and sync sheet (email, last sync, sync now, sign out). The AI section comes with Phase 4; the web's install section does not apply to the apps.

## 3d. Reports
- `src/Analysis.jsx`: period (week / month / year), type, group by category / account / member, share list, trend chart, daily average. The AI summary comes with Phase 4.
- The Laporan tab joins the bottom navigation, between Buku and Catat as on the web.

## Tests
Each PR adds Flutter tests with the web's expected values and keeps `flutter analyze` clean. Web tests keep passing.
