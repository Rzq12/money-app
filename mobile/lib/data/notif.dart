// Reads a bank or e-wallet notification as a transaction. General rules, not one per bank: the
// wording differs between apps and changes, and every result is confirmed by the user.
// Runs in the background engine too (notifMain), so nothing here may use a plugin.
import '../i18n.dart';
import 'logic.dart';
import 'money.dart';
import 'store.dart';

RegExp _re(String s) => RegExp(s, caseSensitive: false);

final _money = _re(r'(?<![a-z])(?:rp|idr)\.?\s*(\d[\d.,]*\d|\d)(?:\s*(ribu|rb|k|juta|jt|miliar|m)(?![a-z0-9]))?');
const _unit = {'rb': 1e3, 'ribu': 1e3, 'k': 1e3, 'jt': 1e6, 'juta': 1e6, 'm': 1e9, 'miliar': 1e9};

// What stands right before an amount that is not what was paid.
final _balance = _re(r'((?<!\b(?:ke|isi|dari) )saldo(?!\s+(?:masuk|bertambah|berkurang))|balance|limit|tersedia|available)[^.\d]{0,20}$');
final _extra = _re(r'(biaya|\bfee|cashback|diskon|discount|minimal|\bmin|hingga|poin)[^.\d]{0,20}$');

final _code = _re(
  r'\b(otp|kode (?:verifikasi|rahasia|keamanan)|verification code|passcode)\b[^\d.]{0,30}\d{4,8}\b'
  r'|\b\d{4,8}\s+(?:adalah|merupakan|is)\b.{0,40}\b(?:otp|kode|code)\b'
  r'|\bmasukkan (?:kode )?(?:otp|pin)\b|\benter (?:the |your )?(?:otp|pin|code)\b',
);
final _failed = _re(
  r'\b(gagal|ditolak|dibatalkan|batal|kadaluarsa|kedaluwarsa|expired|failed|declined|rejected|cancell?ed|unsuccessful|tidak berhasil|pending'
  r'|menunggu|waiting|belum (?:dibayar|berhasil)|selesaikan pembayaran|segera (?:bayar|selesaikan)|meminta|requested|requests)\b',
);
final _refund = _re(r'\b(refund(?:ed)?|pengembalian dana|dana kembali)\b');

// An offer or a bill reminder, unless the text also says that something was done.
final _offer = _re(
  r'\b(promo|diskon|discount|voucher|cashback|hadiah|menangkan|dapatkan|dapetin|nikmati|hemat|gratis|kesempatan|klaim|claim|undian|hingga|yuk|ayo'
  r'|tagihan|cicilan|jatuh tempo|due)\b',
);
final _done = _re(r'\b(berhasil|sukses|telah|sudah|diterima|menerima|masuk|received|successful(?:ly)?|completed|has been)\b');

// Words that would read as a direction and are not one.
final _noise = _re(r'\b(?:terima\s*kasih|makasih|thank(?:s| you)|kartu (?:kredit|debit|debet)|(?:credit|debit) card)\b');
const _wallets = 'gopay|ovo|dana|shopeepay|linkaja|flazz|e-?money|brizzi|tapcash|isaku|astrapay';
final _topUp = _re('\\b(?:top[ -]?up|isi saldo)\\b(?:\\s+(?:saldo|ke|to))*(?:\\s+($_wallets)\\b)?');
final _in = _re(
  r'\b(transfer masuk|(?:dana|uang|saldo) masuk|saldo bertambah|masuk ke (?:rekening|saldo|akun)|terima|menerima|received|dikreditkan|credited|kredit|refund(?:ed)?'
  r'|pengembalian dana|dana kembali|incoming|pemasukan|gaji|bunga)\b'
  // "transfer dari Budi", but not "transfer dari Budi ke Ani" or "pembayaran dari saldo".
  r'|\b(?:transfer|pembayaran|payment|diterima)\b[^.]*\b(?:dari|from)\s+(?!rekening|saldo|akun|kartu|tabungan|your)'
  r'(?![^.]*\b(?:ke|kepada|to)\b(?!\s+(?:rekening |saldo |akun )?(?:anda|kamu|mu|you|your)\b))',
);
final _out = _re(
  r'\b(bayar|membayar|dibayar|pembayaran|payment|paid|transfer|trf|kirim|mengirim|terkirim|sent|debit|debet|didebet|autodebet|pembelian|membeli|beli|purchase'
  r'|belanja|tarik tunai|penarikan|withdraw(?:al|n)?|qris|transaksi|transaction|spent|pengeluaran|pulsa|token)\b',
);

const _nameEnd =
    r'(?=\s+(?:berhasil|sukses|telah|sudah|sebesar|sejumlah|senilai|pada|dengan|melalui|via|pakai|menggunakan|lewat|dari|ke|di|untuk|tgl|tanggal|jam'
    r'|was|is|has|on|using|with|for|from|to|successful(?:ly)?)\b|\s*Rp#|\s*[,;:()\n!]|\.(?:\s|$)|\s*$)';
final _payee = RegExp(r'\b(?:[Dd]i|[Kk]e|[Kk]epada|[Uu]ntuk|[Aa]t|[Tt]o)\s+([A-Z0-9][^\n]*?)' + _nameEnd, multiLine: true);
final _payer = RegExp(r'\b(?:[Dd]ari|[Oo]leh|[Ff]rom)\s+([A-Z0-9][^\n]*?)' + _nameEnd, multiLine: true);
final _own = _re(r'^(rekening|saldo|akun|account|anda|kamu|your|you)\b');

double _value(RegExpMatch m) {
  final unit = m.group(2)?.toLowerCase();
  final n = unit == null ? parseNumber(m.group(1)) : (double.tryParse(m.group(1)!.replaceFirst(',', '.')) ?? double.nan) * _unit[unit]!;
  return n > 0 ? (n * 100).round() / 100 : 0;
}

/// The transaction told by a notification of [app], or null when it tells none: a one-time code, a
/// failed or waiting payment, an offer, a bill reminder, or no amount written with Rp or IDR.
({String type, double amount, String note})? parseNotif({required String title, required String text, required String app}) {
  final all = '$title\n$text'.trim();
  if (_code.hasMatch(all) || (_failed.hasMatch(all) && !_refund.hasMatch(all))) return null;
  if (_offer.hasMatch(all) && !_done.hasMatch(all)) return null;

  final plain = all.replaceAll(_money, ' Rp# ');
  final words = plain.replaceAll(_noise, ' ');
  final top = _topUp.firstMatch(words);
  final String type;
  if (top != null) {
    // A bank that names the wallet it filled paid for it; the wallet itself received it.
    final wallet = top.group(1)?.toLowerCase();
    final self = app.toLowerCase().replaceAll('gojek', 'gopay').replaceAll(_re(r'\bshopee\b'), 'shopeepay');
    type = wallet == null || self.contains(wallet) ? 'income' : 'expense';
  } else if (_in.hasMatch(words)) {
    type = 'income';
  } else if (_out.hasMatch(words)) {
    type = 'expense';
  } else {
    return null;
  }

  double? amount;
  for (final m in _money.allMatches(all)) {
    final before = all.substring(0, m.start);
    if (_balance.hasMatch(before) || (type == 'expense' && _extra.hasMatch(before))) continue;
    final v = _value(m);
    if (v > 0) {
      amount = v;
      break;
    }
  }
  if (amount == null) return null;

  final names = (type == 'income' ? _payer : _payee).allMatches(plain).map((m) => m.group(1)!.trim()).where((n) => n.isNotEmpty && !_own.hasMatch(n));
  final note = names.firstOrNull ?? app;
  return (type: type, amount: amount, note: note.length > 60 ? note.substring(0, 60).trim() : note);
}

bool _alive(Rec? r) => r != null && r['deleted'] != true;

/// [id] when that account can still be used, else the last one used, else the first one.
String? _account(Map<String, Rec> records, Map<String, Object?> settings, Object? id) {
  bool ok(Object? x) => _alive(records[x]) && records[x]!['archived'] != true;
  if (ok(id)) return id as String;
  final last = settings['lastAccountId'];
  if (ok(last)) return last as String;
  return live(records, 'account').where((a) => a['archived'] != true).firstOrNull?['id'] as String?;
}

/// A caught notification ({id, app, title, text, time}) with what it says added: type, amount, note,
/// account, category, and the words of the notification that asks about it. Null when it is no
/// transaction.
Rec? parseItem(Rec item, Map<String, Rec> records, Map<String, Object?> settings, String? accountId) {
  final app = '${item['app'] ?? ''}';
  final p = parseNotif(title: '${item['title'] ?? ''}', text: '${item['text'] ?? ''}', app: app);
  if (p == null) return null;
  final lang = '${settings['lang'] ?? 'id'}';
  final cat = matchRule('${item['title']} ${item['text']}', records, p.type) ?? catByName(p.note, records, p.type) ?? fallbackCat(records, p.type);
  final acc = _account(records, settings, accountId);
  return {
    ...item,
    'state': 'new',
    'type': p.type,
    'amount': p.amount,
    'note': p.note,
    'accountId': acc,
    'categoryId': cat?['id'],
    'notice': {
      'channel': tr(lang, 'nrTitle'),
      'title': tr(lang, p.type == 'income' ? 'nrNewIncome' : 'nrNewExpense').replaceAll('{app}', app).replaceAll('{amount}', formatMoney(p.amount, 'IDR', lang)),
      'body': [if (p.note != app) p.note, if (cat != null) nameOf(cat, lang), if (acc != null) nameOf(records[acc], lang)].join(' · '),
      'add': tr(lang, 'nrAdd'),
      'skip': tr(lang, 'nrSkip'),
      'added': tr(lang, 'nrAdded'),
    },
  };
}

/// The bill an [item] becomes. It keeps the item's id, so saving it twice records it once.
Rec billOf(Rec item, Map<String, Rec> records, Map<String, Object?> settings) {
  final type = '${item['type']}';
  final amount = (item['amount']! as num).toDouble();
  final cat = records[item['categoryId']];
  return {
    'id': item['id'],
    'kind': 'bill',
    'type': type,
    'amount': amount == amount.roundToDouble() ? amount.round() : amount,
    'note': item['note'] ?? '',
    'time': (item['time']! as num).toInt(),
    'bookId': settings['bookId'] ?? 'book-default',
    'accountId': _account(records, settings, item['accountId']),
    'toAccountId': null,
    'categoryId': _alive(cat) && cat!['type'] == type ? cat['id'] : fallbackCat(records, type)?['id'],
    'memberId': 'mem-me',
    'tags': const <String>[],
    'hasPhoto': false,
    'createdAt': DateTime.now().millisecondsSinceEpoch,
  };
}
