# Web ↔ mobile feature parity

Rule: every feature exists on the web app (`src/`, React) **and** the mobile app (`mobile/`, Flutter), working the same way. A new feature or change is built on both in the same PR. This page lists where the two stand and the order the mobile port goes in.

Status: ✅ same on both · 🟡 partly on mobile · ❌ web only

## Where things stand (2026-12-07)

| # | Feature (web source) | Web | Mobile | Gap on mobile |
|---|---|---|---|---|
| 1 | Sign in, sign up, reset password (`More.jsx` AuthScreen) | ✅ | ✅ | — |
| 2 | Sync with Supabase, sync badge (`sync.js`) | ✅ | ✅ | Sync sheet (details, sync now) |
| 3 | Account cards, net assets, hide balances (`Wallet.jsx`) | ✅ | ✅ | — |
| 4 | Account detail (`Wallet.jsx` AccountDetail) | ✅ | 🟡 | Edit button |
| 5 | App shell: bottom nav (Buku, Laporan, Catat, Dompet, Lainnya), Hub page (`App.jsx`, `Settings.jsx` Hub) | ✅ | ❌ | All |
| 6 | Theme: accent colours, dark mode, own icon set + bank/e-wallet logos (`ui.jsx`, `icons.js`, `brands/`) | ✅ | ❌ | Icons, logos, accent, dark |
| 7 | Ledger: month navigation, expense/income/balance summary, budget left, weekly pulse, calendar view, search (`Ledger.jsx`) | ✅ | 🟡 | Everything except the list |
| 8 | Record / edit / delete a transaction: expense, income, transfer, category, account, date, note, tags, member, photo, keypad with sums, split (`BillEditor.jsx`) | ✅ | ❌ | All |
| 9 | Receipt scan and voice entry with AI (`BillEditor.jsx`, `ai.js`) | ✅ | ❌ | All |
| 10 | Account editor: add, edit, delete, type, starting balance, currency, icon/logo, colour (`Wallet.jsx` AccountEditor) | ✅ | ❌ | All |
| 11 | Settings: language, main currency, accent, dark mode, ledgers, categories, members, reset (`Settings.jsx`, `More.jsx` NamedListSheet) | ✅ | ❌ | All |
| 12 | Exchange rates (`Settings.jsx` Rates) | ✅ | ❌ | All |
| 13 | Reports: by category/account/member, trend, period, AI summary (`Analysis.jsx`) | ✅ | ❌ | All |
| 14 | Budgets (`Money.jsx` Budgets) | ✅ | ❌ | All |
| 15 | Savings goals with deposits (`Money.jsx` Goals) | ✅ | ❌ | All |
| 16 | Debts and loans (`Money.jsx` Debts) | ✅ | ❌ | All |
| 17 | Recurring transactions (`Money.jsx` Recurring, `logic.js` runRecurring) | ✅ | ❌ | All |
| 18 | Auto-category rules (`Money.jsx` Rules) | ✅ | ❌ | All |
| 19 | Portfolio with live prices (`Tools.jsx` Portfolio) | ✅ | ❌ | All |
| 20 | Split bill (`Tools.jsx` Split) | ✅ | ❌ | All |
| 21 | AI chat about your money (`Tools.jsx` Chat, `ChatBubble.jsx`) | ✅ | ❌ | All |
| 22 | Import from a file (`Import.jsx`) | ✅ | ❌ | All |
| 23 | Backup and restore (`More.jsx`) | ✅ | ❌ | All |
| 24 | Mortgage (KPR) and income tax (PPh 21) calculators (`Tools.jsx` Kpr, Pph) | ✅ | ❌ | All |

## Order of the mobile port

The order follows the phases in the [Flutter migration plan](superpowers/plans/2026-11-19-flutter-mobile-migration.md). Phase 1 (foundation) is merged. Each phase gets its own plan file when the phase before it is merged, and is delivered in PRs that each leave both apps working.

| Phase | Covers rows | Notes |
|---|---|---|
| 2. Design system | 5 (nav shell only), 6 | Tokens from `src/styles.css`, Geist fonts, in-house icons generated from `src/icons.js`, brand logos via `flutter_svg`, accent + dark mode, Sheet / Segmented / PeriodNav. Replaces the Material icons the account cards and account screen use for now. |
| 3. Core money | 4, 5, 7, 8, 10, 11, 12, 13, 17 (runner) | Port of `src/logic.js` with the same tests, Ledger + BillEditor, Analysis, Wallet + Settings, bottom nav, recurring runner after the first sync. |
| 4. Tools | 2 (sync sheet), 9, 14–24 | Budgets, goals, debts, recurring, rules, portfolio, split, KPR, PPh 21, import, backup, receipt photos, AI chat and receipt/voice. |
| 5. Cutover | — | Flutter APK replaces the Capacitor one (same app id and keystore). |

Logic that both apps need (balances, recurring dates, budgets, money formatting) is ported with the same tests: `tests/*.test.js` on the web, `mobile/test/` on the phone, with the same expected values.

When a row reaches ✅, update this table in the same PR.
