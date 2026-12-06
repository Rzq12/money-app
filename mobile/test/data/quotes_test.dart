import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kasku_plus/data/quotes.dart';

/// A fake Yahoo: chart prices by ticker, and search results.
MockClient fakeYahoo(Map<String, (double, String, double?)> prices, {List<Map<String, Object?>> search = const [], bool down = false}) => MockClient((req) async {
  if (down) throw http.ClientException('offline');
  final path = req.url.path;
  if (path.startsWith('/v1/finance/search')) return http.Response(jsonEncode({'quotes': search}), 200);
  final sym = Uri.decodeComponent(path.split('/').last);
  final p = prices[sym];
  if (p == null) return http.Response('{}', 404);
  return http.Response(
    jsonEncode({
      'chart': {
        'result': [
          {
            'meta': {'regularMarketPrice': p.$1, 'currency': p.$2, 'chartPreviousClose': p.$3, 'regularMarketTime': 1700000000, 'shortName': '$sym name'},
          },
        ],
      },
    }),
    200,
  );
});

void main() {
  test('codes are cleaned and mapped to Yahoo tickers', () {
    expect(cleanSymbol('saham', ' bbca.jk '), 'BBCA');
    expect(cleanSymbol('kripto', 'btc-usd'), 'BTC');
    expect(yahooSymbol({'type': 'saham', 'symbol': 'BBCA'}), 'BBCA.JK');
    expect(yahooSymbol({'type': 'saham', 'name': 'tlkm'}), 'TLKM.JK'); // older holdings kept the code in the name
    expect(yahooSymbol({'type': 'kripto', 'symbol': 'BTC'}), 'BTC-USD');
    expect(yahooSymbol({'type': 'saham_luar', 'symbol': 'aapl'}), 'AAPL');
    expect(yahooSymbol({'type': 'emas', 'symbol': gold}), 'GC=F');
    expect(yahooSymbol({'type': 'emas'}), isNull);
    expect(yahooSymbol({'type': 'reksadana', 'symbol': 'X'}), isNull);
  });

  test('London prices in pence become pounds', () {
    final q = readMeta({
      'chart': {
        'result': [
          {
            'meta': {'regularMarketPrice': 250, 'currency': 'GBp', 'chartPreviousClose': 200},
          },
        ],
      },
    })!;
    expect((q.price, q.prev, q.currency), (2.5, 2.0, 'GBP'));
    expect(readMeta({'chart': {'result': []}}), isNull);
  });

  test('holdings are priced in the main currency, gold per gram, with the day\'s change', () async {
    final quotes = Quotes(fakeYahoo({'BBCA.JK': (9000, 'IDR', 8000), 'AAPL': (200, 'USD', null), 'USDIDR=X': (16000, 'IDR', null), 'GC=F': (2000, 'USD', null)}));
    final q = await quotes.quoteHoldings([
      {'id': 'a', 'type': 'saham', 'symbol': 'BBCA'},
      {'id': 'b', 'type': 'saham_luar', 'symbol': 'AAPL'},
      {'id': 'c', 'type': 'emas', 'symbol': gold},
      {'id': 'd', 'type': 'saham', 'symbol': 'NOPE'},
      {'id': 'e', 'type': 'reksadana', 'name': 'Dana'},
    ], 'IDR');
    expect(q.keys.toSet(), {'a', 'b', 'c'});
    expect(q['a']!.price, 9000);
    expect(q['a']!.changePct, closeTo(12.5, 1e-9));
    expect((q['b']!.price, q['b']!.native, q['b']!.currency), (3200000, 200, 'USD'));
    expect(q['c']!.price, closeTo(2000 * 16000 / 31.1034768, 1e-6));
  });

  test('Yahoo out of reach is an error, an unknown code is just missing', () async {
    await expectLater(Quotes(fakeYahoo({}, down: true)).quoteHoldings([
      {'id': 'a', 'type': 'saham', 'symbol': 'BBCA'},
    ], 'IDR'), throwsA(isA<http.ClientException>()));
    expect(
      await Quotes(fakeYahoo({'X.JK': (1, 'IDR', null)})).quoteHoldings([
        {'id': 'a', 'type': 'saham', 'symbol': 'BBCA'},
        {'id': 'b', 'type': 'saham', 'symbol': 'X'},
      ], 'IDR'),
      hasLength(1),
    );
  });

  test('search keeps one market\'s listings in the stored code form', () async {
    final quotes = Quotes(
      fakeYahoo(
        {},
        search: [
          {'symbol': 'BBCA.JK', 'exchange': 'JKT', 'longname': 'Bank Central Asia', 'exchDisp': 'Jakarta'},
          {'symbol': 'BBCA', 'exchange': 'PNK', 'quoteType': 'EQUITY'},
          {'symbol': 'BBCA.JK', 'exchange': 'JKT', 'shortname': 'dup'},
        ],
      ),
    );
    final found = await quotes.searchSymbols('saham', 'bca');
    expect(found, [(symbol: 'BBCA', name: 'Bank Central Asia', exchange: 'Jakarta')]);
    expect(await quotes.searchSymbols('saham', 'b'), isEmpty);
  });
}
