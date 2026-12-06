// Money logic shared with the web app: a port of src/logic.js with the same names and behaviour,
// tested with the same expectations (tests/*.test.js → test/data/logic_test.dart).
import 'period.dart' show firstDayOfWeek;
import 'store.dart';

const _day = Duration(days: 1);

num _n(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;
int _ms(DateTime d) => d.millisecondsSinceEpoch;
DateTime _date(num ms) => DateTime.fromMillisecondsSinceEpoch(ms.toInt());

/// "2026-11-18" for the local day holding [ms].
String dayKeyOf(num ms) {
  final d = _date(ms);
  return '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
}

/// Epoch ms of "2026-11-18" at hour [h], local time.
int fromDateInput(String s, [int h = 12]) {
  final p = s.split('-').map(int.parse).toList();
  return _ms(DateTime(p[0], p[1], p[2], h));
}

// ---------- currency: rates are "1 unit of CODE = rate units of the base currency" ----------

bool hasRate(Map<String, Rec> records, String? code, String base) {
  if (code == null || code == base) return true;
  final r = records['rate-$code'];
  return r != null && r['deleted'] != true && _n(r['rate']) > 0;
}

/// Currencies used by live accounts that have no rate to the main currency yet.
List<String> missingRates(Map<String, Rec> records, String base) =>
    {for (final a in live(records, 'account')) '${a['currency'] ?? base}'}.where((c) => !hasRate(records, c, base)).toList();

/// A bill's amount in the main currency.
double billBase(Rec b, Map<String, Rec> records, String base) =>
    _n(b['amount']).toDouble() * rateOf(records, records[b['accountId']]?['currency'] as String?, base);

// ---------- periods and budgets ----------

/// [start, end) in epoch ms of [period] ('week', 'month', 'year' or 'custom' with b.start/b.end).
(int, int) rangeOf(String period, num now, String lang, [Rec? b]) {
  final d = _date(now);
  if (period == 'custom' && b?['start'] != null && b?['end'] != null) return (_n(b!['start']).toInt(), _n(b['end']).toInt() + _day.inMilliseconds);
  if (period == 'year') return (_ms(DateTime(d.year)), _ms(DateTime(d.year + 1)));
  if (period == 'week') {
    final s = DateTime(d.year, d.month, d.day - ((d.weekday % 7 - firstDayOfWeek(lang) + 7) % 7));
    return (_ms(s), _ms(DateTime(s.year, s.month, s.day + 7)));
  }
  return (_ms(DateTime(d.year, d.month)), _ms(DateTime(d.year, d.month + 1)));
}

/// What a budget has spent in its current period, in the main currency.
({double spent, int start, int end}) budgetSpent(Rec b, Map<String, Rec> records, Map<String, Object?> settings, num now) {
  final (start, end) = rangeOf('${b['period'] ?? 'month'}', now, '${settings['lang'] ?? 'id'}', b);
  final base = '${settings['currency'] ?? 'IDR'}';
  var spent = 0.0;
  for (final x in live(records, 'bill')) {
    final t = _n(x['time']);
    if (x['type'] != 'expense' || (x['bookId'] ?? 'book-default') != b['bookId'] || t < start || t >= end) continue;
    if (b['categoryId'] != null && x['categoryId'] != b['categoryId']) continue;
    spent += billBase(x, records, base);
  }
  return (spent: spent, start: start, end: end);
}

/// The overall monthly budget (no category) of a book: the one the ledger header shows.
Rec? mainBudget(Map<String, Rec> records, String bookId) {
  for (final b in live(records, 'budget')) {
    if (b['bookId'] == bookId && b['categoryId'] == null && (b['period'] ?? 'month') == 'month') return b;
  }
  return null;
}

// ---------- goals: deposits are real transfers that carry the goal's id ----------

/// What a goal holds, in its account's currency: deposits in (converted from the source account's
/// currency), withdrawals out.
double goalSaved(Rec goal, Map<String, Rec> records, String base) {
  var sum = 0.0;
  for (final b in live(records, 'bill')) {
    if (b['goalId'] != goal['id'] || b['type'] != 'transfer') continue;
    final amt = _n(b['amount']).toDouble();
    if (b['toAccountId'] == goal['accountId']) {
      sum += amt * rateOf(records, records[b['accountId']]?['currency'] as String?, base) / rateOf(records, records[goal['accountId']]?['currency'] as String?, base);
    } else if (b['accountId'] == goal['accountId']) {
      sum -= amt;
    }
  }
  return sum;
}

/// What has been paid back on a debt (paidOf in src/Money.jsx).
double debtPaid(Rec d) => [for (final p in (d['payments'] as List?) ?? const []) _n((p as Map)['amount']).toDouble()].fold(0.0, (a, b) => a + b);

// ---------- rules and quick entry ----------

/// The category of the longest rule keyword found in [text], optionally of one [type].
Rec? matchRule(String? text, Map<String, Rec> records, [String? type]) {
  final low = (text ?? '').toLowerCase();
  Rec? best;
  for (final r in live(records, 'rule')) {
    final c = records[r['categoryId']];
    final kw = r['keyword'] as String?;
    if (kw == null || kw.isEmpty || c == null || c['deleted'] == true || (type != null && c['type'] != type)) continue;
    if (low.contains(kw.toLowerCase()) && (best == null || kw.length > (best['keyword'] as String).length)) best = r;
  }
  return best == null ? null : records[best['categoryId']];
}

double _parseFloat(String s) {
  final m = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)').firstMatch(s);
  return m == null ? double.nan : double.parse(m.group(0)!);
}

/// A number written the Indonesian way ("1.250.000", "25.000,50") or the English way
/// ("1,250,000.75"), with "Rp", spaces and parentheses for negatives allowed. NaN when there is none.
double parseNumber(Object? v) {
  if (v is num) return v.toDouble();
  var s = '${v ?? ''}'.replaceAll(RegExp(r'rp\.?|idr|\s', caseSensitive: false), '');
  if (s.isEmpty) return double.nan;
  final neg = RegExp(r'^\(.*\)$').hasMatch(s) || s.startsWith('-');
  s = s.replaceAll(RegExp(r'[()+-]'), '');
  double n;
  if (RegExp(r'^\d{1,3}(\.\d{3})+(,\d+)?$').hasMatch(s)) {
    n = _parseFloat(s.replaceAll('.', '').replaceFirst(',', '.'));
  } else if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d+)?$').hasMatch(s)) {
    n = _parseFloat(s.replaceAll(',', ''));
  } else {
    n = _parseFloat(s.replaceFirst(',', '.'));
  }
  return neg ? -n : n;
}

const _unit = {'rb': 1e3, 'ribu': 1e3, 'k': 1e3, 'jt': 1e6, 'juta': 1e6, 'm': 1e9, 'miliar': 1e9};
final _amount = RegExp(r'(rp\.?\s*)?(\d[\d.,]*\d|\d)\s*(ribu|rb|k|juta|jt|miliar|m)?(?![a-z0-9])', caseSensitive: false);

/// The money amount in a sentence. A number with "Rp" or a unit (rb, jt…) wins over a bare number,
/// so "makan 2 porsi 25rb" is 25.000; among bare numbers the largest wins ("beli 3 kopi 45000").
({double value, String match})? parseAmount(String? text) {
  ({double n, bool strong, String match})? best;
  for (final m in _amount.allMatches(text ?? '')) {
    final unit = (m.group(3) ?? '').toLowerCase();
    final n = unit.isNotEmpty ? _parseFloat(m.group(2)!.replaceFirst(',', '.')) * _unit[unit]! : parseNumber(m.group(2));
    if (!(n > 0)) continue;
    final strong = unit.isNotEmpty || m.group(1) != null;
    if (best == null || (strong && !best.strong) || (strong == best.strong && n > best.n)) best = (n: n, strong: strong, match: m.group(0)!);
  }
  return best == null ? null : (value: (best.n * 100).round() / 100, match: best.match);
}

final _incomeWords = RegExp(r'\b(masuk|gaji|gajian|terima|diterima|menerima|pemasukan|bonus|dapat|income|salary|received|credited)\b', caseSensitive: false);

/// "Lainnya" for income, "Harian" for expenses, else the first category of that type.
Rec? fallbackCat(Map<String, Rec> records, String type) {
  final pref = records[type == 'income' ? 'cat-other-in' : 'cat-daily'];
  if (pref != null && pref['deleted'] != true) return pref;
  for (final c in live(records, 'category')) {
    if (c['type'] == type) return c;
  }
  return null;
}

/// The category whose name appears as a word in [text].
Rec? catByName(String? text, Map<String, Rec> records, [String? type]) {
  final low = (text ?? '').toLowerCase();
  if (low.isEmpty) return null;
  for (final c in live(records, 'category')) {
    if (type != null && c['type'] != type) continue;
    final names = [c['name'], (c['names'] as Map?)?['id'], (c['names'] as Map?)?['en']].whereType<String>().where((n) => n.isNotEmpty);
    if (names.any((n) => RegExp('(^|[^a-z])${RegExp.escape(n.toLowerCase())}([^a-z]|\$)').hasMatch(low))) return c;
  }
  return null;
}

/// "makan siang 25rb" → type, amount, note, category and how the category was found
/// ('rule', 'name' or 'fallback'). Null when no amount is found.
({String type, double amount, String note, Rec? category, String how})? parseQuick(String text, Map<String, Rec> records) {
  final a = parseAmount(text);
  if (a == null) return null;
  final rule = matchRule(text, records);
  final type = rule != null ? '${rule['type']}' : _incomeWords.hasMatch(text) ? 'income' : 'expense';
  final byName = rule != null ? null : catByName(text, records, type);
  final note = text.replaceFirst(a.match, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return (type: type, amount: a.value, note: note, category: rule ?? byName ?? fallbackCat(records, type), how: rule != null ? 'rule' : byName != null ? 'name' : 'fallback');
}

// ---------- recurring bills ----------

/// The date after [ms] for a 'daily', 'weekly' or 'monthly' schedule. Monthly keeps [anchorDay],
/// moved to the month's last day when the month is shorter (31st → Feb 28).
int nextDate(num ms, String? freq, [int? anchorDay]) {
  final d = _date(ms);
  if (freq == 'daily') return _ms(DateTime(d.year, d.month, d.day + 1, d.hour, d.minute, d.second, d.millisecond));
  if (freq == 'weekly') return _ms(DateTime(d.year, d.month, d.day + 7, d.hour, d.minute, d.second, d.millisecond));
  final day = anchorDay ?? d.day;
  final last = DateTime(d.year, d.month + 2, 0).day;
  return _ms(DateTime(d.year, d.month + 1, day < last ? day : last, d.hour, d.minute));
}

/// The first date of a schedule after [now], skipping dates that passed while it was paused.
int nextAfter(num ms, String? freq, int? day, num now) {
  var next = ms.toInt();
  var guard = 0;
  while (next <= now && guard++ < 100000) {
    next = nextDate(next, freq, day);
  }
  return next;
}

/// Creates every recurring bill that is due and returns how many. Ids come from the schedule and
/// the date, so two devices that both run this make the same record, not a duplicate. A made bill
/// carries its due time as updatedAt, and moving the schedule on keeps the schedule's own
/// updatedAt, so an edit, delete or pause from another device is newer and wins (BUG-002).
int runRecurring(RecordStore store, num now) {
  var made = 0;
  for (final r in live(store.records, 'recurring')) {
    if (r['active'] != true || r['next'] == null) continue;
    final start = _n(r['next']).toInt();
    var next = start;
    var guard = 0;
    while (next <= now && guard++ < 10000) {
      final id = '${r['id']}@${dayKeyOf(next)}';
      if (store.records[id] == null) {
        final transfer = r['type'] == 'transfer';
        final ok = store.put({
          'id': id, 'kind': 'bill', 'type': r['type'], 'amount': r['amount'], 'note': r['note'] ?? '', 'time': next,
          'bookId': r['bookId'], 'accountId': r['accountId'], 'toAccountId': transfer ? r['toAccountId'] : null,
          'categoryId': transfer ? null : r['categoryId'], 'memberId': r['memberId'] ?? 'mem-me', 'recurringId': r['id'], 'createdAt': now,
        }, at: next);
        if (ok == null) return made; // storage full: stop here, the schedule still points at this date
        made++;
      }
      next = nextDate(next, r['freq'] as String?, (r['day'] as num?)?.toInt());
    }
    if (next != start) store.put({'id': r['id'], 'next': next}, at: _n(r['updatedAt']) + 0.001);
  }
  return made;
}

// ---------- ledger ----------

/// Expense and income of [bills] in the main currency (sumOf in src/Ledger.jsx).
({double exp, double inc}) sumOf(Iterable<Rec> bills, Map<String, Rec> records, String base) {
  var exp = 0.0, inc = 0.0;
  for (final b in bills) {
    if (b['type'] == 'expense') exp += billBase(b, records, base);
    if (b['type'] == 'income') inc += billBase(b, records, base);
  }
  return (exp: exp, inc: inc);
}

/// The weekly pulse (weeklyPulse in src/Ledger.jsx, after the original's home-screen widget): this
/// week's expense per day in the main currency, which day is today, today's and the week's total.
({DateTime weekStart, List<double> vals, int todayIdx, double today, double week}) weeklyPulse(Iterable<Rec> bills, Map<String, Rec> records, String base, String lang, DateTime now) {
  final (s, _) = rangeOf('week', now.millisecondsSinceEpoch, lang);
  final ws = _date(s);
  final vals = List<double>.filled(7, 0);
  int dayIndex(DateTime d) => DateTime(d.year, d.month, d.day).difference(ws).inHours ~/ 24;
  for (final b in bills) {
    if (b['type'] != 'expense') continue;
    final i = dayIndex(_date(_n(b['time'])));
    if (i >= 0 && i < 7) vals[i] += billBase(b, records, base);
  }
  final todayIdx = dayIndex(now);
  return (weekStart: ws, vals: vals, todayIdx: todayIdx, today: todayIdx >= 0 && todayIdx < 7 ? vals[todayIdx] : 0, week: vals.fold(0, (a, v) => a + v));
}

/// Search as on the web ledger: ">1.000" and "<500" compare amounts, a written amount ("25.000")
/// finds bills with that amount, anything else matches note, amount, title, account and #tags.
List<Rec> searchBills(String query, Iterable<Rec> bills, Map<String, Rec> records, String lang) {
  final k = query.trim().toLowerCase();
  if (k.isEmpty) return [];
  final gt = k.startsWith('>'), lt = k.startsWith('<');
  final bare = k.replaceFirst(RegExp(r'^[<>]\s*'), '');
  final n = RegExp(r'^(rp\.?\s*)?[\d.,]+$').hasMatch(bare) ? parseNumber(bare) : double.nan;
  String numText(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';
  return bills.where((b) {
    final amount = _n(b['amount']);
    if (gt && !n.isNaN) return amount > n;
    if (lt && !n.isNaN) return amount < n;
    if (!n.isNaN && numText(amount).contains(numText(n))) return true;
    final title = b['type'] == 'transfer' ? '${nameOf(records[b['accountId']], lang)} → ${nameOf(records[b['toAccountId']], lang)}' : nameOf(records[b['categoryId']], lang);
    final hay = [b['note'] ?? '', numText(amount), title, nameOf(records[b['accountId']], lang), ...((b['tags'] as List?) ?? const []).map((x) => '#$x')].join(' ').toLowerCase();
    return hay.contains(k);
  }).toList();
}
