# Web ↔ mobile feature parity

Rule: every feature exists on the web app (`src/`, React) **and** the mobile app (`mobile/`, Flutter), working the same way. A new feature or change is built on both in the same PR. This page lists where the two stand and the order the mobile port goes in.

Status: ✅ same on both · 🟡 partly on mobile · ❌ web only · 📱 mobile only, on purpose

## Where things stand (2026-12-15)

| # | Feature (web source) | Web | Mobile | Gap on mobile |
|---|---|---|---|---|
| 1 | Sign in, sign up with the e-mail code, reset password (`More.jsx` AuthScreen), "e-mail verified" message (`VerifiedScreen`) | ✅ | ✅ | Links in e-mails open the web app, also when they were asked for on the phone: the reset link asks for the new password (`NewPasswordScreen`), the sign-up link says the e-mail is verified. Typing the code on the phone after that says it was verified already. |
| 2 | Sync with Supabase, sync badge (`sync.js`) | ✅ | ✅ | — |
| 3 | Account cards, which cards the ledger shows, net assets, hide balances (`Wallet.jsx`) | ✅ | ✅ | — |
| 4 | Account detail (`Wallet.jsx` AccountDetail) | ✅ | ✅ | — |
| 5 | App shell: bottom nav (Buku, Laporan, Catat, Dompet, Lainnya), Hub page (`App.jsx`, `Settings.jsx` Hub) | ✅ | ✅ | — |
| 6 | Theme: accent colours, dark mode, own icon set + bank/e-wallet logos (`ui.jsx`, `icons.js`, `brands/`) | ✅ | ✅ | — |
| 7 | Ledger: month navigation, expense/income/balance summary, budget left, weekly pulse, calendar view, search (`Ledger.jsx`) | ✅ | ✅ | — |
| 8 | Record / edit / delete a transaction: expense, income, transfer, category, account, date, note, tags, member, photo, keypad with sums, split (`BillEditor.jsx`) | ✅ | ✅ | — |
| 9 | Receipt scan and voice entry with AI (`BillEditor.jsx`, `ai.js`) | ✅ | ✅ | — |
| 10 | Account editor: add, edit, delete, type, starting balance, currency, icon/logo, colour (`Wallet.jsx` AccountEditor) | ✅ | ✅ | — |
| 11 | Settings: language, main currency, accent, dark mode, ledgers, categories, members, reset (`Settings.jsx`, `More.jsx` NamedListSheet) | ✅ | ✅ | — |
| 12 | Exchange rates (`Settings.jsx` Rates) | ✅ | ✅ | — |
| 13 | Reports: by category/account/member, trend, period, AI summary (`Analysis.jsx`) | ✅ | ✅ | — |
| 14 | Budgets (`Money.jsx` Budgets) | ✅ | ✅ | — |
| 15 | Savings goals with deposits (`Money.jsx` Goals) | ✅ | ✅ | — |
| 16 | Debts and loans (`Money.jsx` Debts) | ✅ | ✅ | — |
| 17 | Recurring transactions (`Money.jsx` Recurring, `logic.js` runRecurring) | ✅ | ✅ | — |
| 18 | Auto-category rules (`Money.jsx` Rules) | ✅ | ✅ | — |
| 19 | Portfolio with live prices (`Tools.jsx` Portfolio) | ✅ | ✅ | — |
| 20 | Split bill (`Tools.jsx` Split) | ✅ | ✅ | — |
| 21 | AI chat about your money (`Tools.jsx` Chat, `ChatBubble.jsx`) | ✅ | ✅ | — |
| 22 | Import from a file (`Import.jsx`) | ✅ | ✅ | — |
| 23 | Backup and restore (`More.jsx`) | ✅ | ✅ | — |
| 24 | Mortgage (KPR) and income tax (PPh 21) calculators (`Tools.jsx` Kpr, Pph) | ✅ | ✅ | — |
| 25 | Transactions from bank and e-wallet notifications (`mobile/lib/screens/notif_screen.dart`) | 📱 | ✅ | Android only: a browser and iOS cannot read other apps' notifications. The user asked for no web version (2026-12-26). |

## Order of the mobile port

The order follows the phases in the [Flutter migration plan](superpowers/plans/2026-11-19-flutter-mobile-migration.md). Phases 1 to 4 are merged (PRs #11 to #25), so every row above is on both apps; Phase 5 (cutover) is next. Each phase gets its own plan file when the phase before it is merged, and is delivered in PRs that each leave both apps working.

| Phase | Covers rows | Notes |
|---|---|---|
| 2. Design system | 5 (nav shell only), 6 | Tokens from `src/styles.css`, Geist fonts, in-house icons generated from `src/icons.js`, brand logos via `flutter_svg`, accent + dark mode, Sheet / Segmented / PeriodNav. Replaces the Material icons the account cards and account screen use for now. |
| 3. Core money | 4, 5, 7, 8, 10, 11, 12, 13, 17 (runner) | Port of `src/logic.js` with the same tests, Ledger + BillEditor, Analysis, Wallet + Settings, bottom nav, recurring runner after the first sync. |
| 4. Tools | 2 (sync sheet), 9, 14–24 | Budgets, goals, debts, recurring, rules, portfolio, split, KPR, PPh 21, import, backup, receipt photos, AI chat and receipt/voice. |
| 5. Cutover | — | Flutter APK replaces the Capacitor one (same app id and keystore). |

Logic that both apps need (balances, recurring dates, budgets, money formatting) is ported with the same tests: `tests/*.test.js` on the web, `mobile/test/` on the phone, with the same expected values.

When a row reaches ✅, update this table in the same PR.
