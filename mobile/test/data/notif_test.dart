import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/notif.dart';
import 'package:kasku_plus/data/store.dart';

String nb(Object? s) => '$s'.replaceAll('\u00a0', ' ');

void main() {
  (String, double, String)? read(String text, {String title = '', String app = 'BCA mobile'}) {
    final p = parseNotif(title: title, text: text, app: app);
    return p == null ? null : (p.type, p.amount, p.note);
  }

  group('expenses', () {
    for (final (text, amount, note) in [
      ('Pembayaran QRIS Rp 25.000 di KOPI KENANGAN berhasil', 25000.0, 'KOPI KENANGAN'),
      ('Transfer Rp1.000.000,00 ke BUDI SANTOSO berhasil.', 1000000.0, 'BUDI SANTOSO'),
      ('Transaksi kartu kredit IDR 1,250,000.00 di TOKOPEDIA pada 26/12/2026', 1250000.0, 'TOKOPEDIA'),
      ('Kamu membayar Rp18.500 ke Warung Bu Sri pakai GoPay', 18500.0, 'Warung Bu Sri'),
      ('Payment of IDR 75,000 to Netflix was successful', 75000.0, 'Netflix'),
      ('Tarik tunai Rp 500.000 berhasil. Saldo Rp 2.300.000', 500000.0, 'BCA mobile'),
      ('Pengeluaran baru Rp1jt', 1000000.0, 'BCA mobile'),
    ]) {
      test(text, () => expect(read(text), ('expense', amount, note)));
    }
  });

  group('income', () {
    for (final (text, amount, note) in [
      ('Transfer masuk Rp500.000 dari ANI WIJAYA', 500000.0, 'ANI WIJAYA'),
      ('Kamu menerima Rp 50.000 dari Budi', 50000.0, 'Budi'),
      ('Dana masuk Rp 7.500.000 ke rekening Anda', 7500000.0, 'BCA mobile'),
      ('You received IDR 100,000 from Sari', 100000.0, 'Sari'),
      ('Pengembalian dana Rp45.000 dari Shopee telah masuk', 45000.0, 'Shopee'),
      ('Transfer Rp10.000 dari BUDI ke rekening Anda berhasil', 10000.0, 'BUDI'),
    ]) {
      test(text, () => expect(read(text), ('income', amount, note)));
    }
  });

  test('a top-up is income for the wallet that gets it and an expense for the bank that pays', () {
    expect(read('Top up GoPay Rp100.000 berhasil', app: 'BCA mobile')?.$1, 'expense');
    expect(read('Top up GoPay Rp100.000 berhasil', app: 'GoPay')?.$1, 'income');
    expect(read('Top up Rp100.000 berhasil', app: 'OVO')?.$1, 'income');
  });

  test('"terima kasih" is not income', () {
    expect(read('Pembayaran Rp30.000 berhasil. Terima kasih dari Kopi Kenangan')?.$1, 'expense');
  });

  test('a real payment is kept when a promo or an OTP warning follows it', () {
    expect(read('Pembayaran Rp30.000 di INDOMARET berhasil. Dapatkan cashback Rp5.000 lagi!'), ('expense', 30000.0, 'INDOMARET'));
    expect(read('Transfer Rp30.000 ke BUDI berhasil. Jangan berikan kode OTP kepada siapa pun'), ('expense', 30000.0, 'BUDI'));
  });

  test('the balance, the fee and the limit are never the amount', () {
    expect(read('Saldo: Rp 9.000.000. Pembayaran Rp 12.000 di ALFAMART berhasil')?.$2, 12000);
    expect(read('Transfer ke BUDI berhasil. Biaya admin Rp2.500, nominal Rp200.000')?.$2, 200000);
    expect(read('Pembayaran berhasil. Sisa saldo kamu Rp 80.000'), isNull);
  });

  group('skipped', () {
    for (final text in [
      'Kode OTP Anda 123456 untuk transaksi Rp 500.000',
      'Masukkan OTP untuk pembayaran Rp 500.000 di TOKOPEDIA',
      '482913 adalah kode verifikasi pembayaran Rp50.000',
      'Pembayaran Rp 25.000 di KOPI KENANGAN gagal',
      'Transaksi Rp 25.000 dibatalkan',
      'Menunggu pembayaran Rp 25.000 ke Tokopedia',
      'Diskon Rp 50.000 untuk pembayaran pertama kamu!',
      'Dapatkan cashback hingga Rp100.000 setiap transfer',
      'Tagihan kartu kredit Rp1.200.000 jatuh tempo besok, segera bayar',
      'Budi meminta Rp 50.000 dari kamu',
      'Login baru di perangkat lain',
      'Pembayaran berhasil',
      'Harga emas hari ini Rp 1.900.000',
      '',
    ]) {
      test('"$text"', () => expect(read(text), isNull));
    }
  });

  test('the title counts too', () {
    expect(read('Rp 25.000 ke GRAB', title: 'Pembayaran berhasil'), ('expense', 25000.0, 'GRAB'));
  });

  group('items', () {
    final records = {
      ...defaultRecords(),
      'r1': <String, Object?>{'id': 'r1', 'kind': 'rule', 'keyword': 'kopi', 'categoryId': 'cat-food'},
    };
    Rec item(String text) => {'id': 'i1', 'app': 'BCA mobile', 'title': '', 'text': text, 'time': 1000, 'state': 'raw'};

    test('the category follows the rules, and the notice says what it is', () {
      final p = parseItem(item('Pembayaran Rp 1.000.000 di KOPI KENANGAN berhasil'), records, const {'lang': 'id'}, 'acc-bank')!;
      expect((p['state'], p['categoryId'], p['accountId']), ('new', 'cat-food', 'acc-bank'));
      final n = p['notice']! as Map;
      expect(nb(n['title']), 'Pengeluaran Rp 1.000.000 di BCA mobile');
      expect(n['body'], 'KOPI KENANGAN · Makan · Kartu debit');
      expect((n['add'], n['skip']), ('Tambahkan', 'Tidak'));
    });

    test('an income without a rule gets the fallback category', () {
      expect(parseItem(item('Transfer masuk Rp500.000 dari ANI'), records, const {'lang': 'en'}, 'acc-bank')!['categoryId'], 'cat-other-in');
    });

    test('text that is no transaction gives nothing', () {
      expect(parseItem(item('Promo akhir tahun'), records, const {}, 'acc-bank'), isNull);
    });

    test('the bill takes the item id, and a deleted account or category falls back', () {
      final p = parseItem(item('Pembayaran Rp 5.000 di KOPI'), records, const {}, 'acc-bank')!;
      final gone = {
        ...records,
        for (final id in ['acc-bank', 'cat-food']) id: {...records[id]!, 'deleted': true},
      };
      final b = billOf(p, records, const {'bookId': 'book-default'});
      expect((b['id'], b['kind'], b['type'], b['amount'], b['time']), ('i1', 'bill', 'expense', 5000, 1000));
      expect((b['accountId'], b['categoryId'], b['bookId'], b['memberId']), ('acc-bank', 'cat-food', 'book-default', 'mem-me'));
      final f = billOf(p, gone, const {'bookId': 'book-default', 'lastAccountId': 'acc-ewallet'});
      expect((f['accountId'], f['categoryId']), ('acc-ewallet', 'cat-daily'));
    });
  });
}
