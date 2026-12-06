// Live prices for the portfolio from Yahoo Finance's chart endpoint (no API key), a port of
// src/quotes.js. The phone calls Yahoo directly, as the web's Android/iOS app does, so no proxy.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'store.dart';

const _yahoo = 'https://query1.finance.yahoo.com';
const _troyOunceGrams = 31.1034768;

/// Holding types whose price can follow the market. Reksadana has no free feed and stays manual.
const liveKinds = ['saham', 'saham_luar', 'kripto', 'emas'];

/// The symbol stored on an emas holding that follows the world gold price.
const gold = 'XAU';

/// The code the user typed, cleaned for storage: "bbca.jk" → "BBCA", " btc " → "BTC".
String cleanSymbol(String type, Object? s) {
  var v = '${s ?? ''}'.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  if (type == 'saham') v = v.replaceAll(RegExp(r'\.JK$'), '');
  if (type == 'kripto') v = v.replaceAll(RegExp(r'-(USD|IDR)$'), '');
  return v;
}

/// The Yahoo ticker of a holding, or null when its price is typed by hand. Older IDX holdings kept the
/// code in the name.
String? yahooSymbol(Rec h) {
  final name = '${h['name'] ?? ''}';
  final sym = (h['symbol'] as String?)?.isNotEmpty == true ? h['symbol'] as String : (h['type'] == 'saham' && RegExp(r'^[A-Za-z]{4}$').hasMatch(name) ? name : '');
  if (sym.isEmpty) return null;
  return switch (h['type']) {
    'saham' => '${cleanSymbol('saham', sym)}.JK',
    'saham_luar' => cleanSymbol('saham_luar', sym),
    'kripto' => '${cleanSymbol('kripto', sym)}-USD',
    'emas' when sym == gold => 'GC=F',
    _ => null,
  };
}

/// One market quote.
typedef Quote = ({double price, double? prev, String currency, int time, String? name});

/// A holding's price per unit in the main currency, and in the market's own currency.
typedef HoldingQuote = ({double price, double native, String currency, double? changePct, int time, String? name});

/// One listing found by a search: the stored code, the company name and the exchange.
typedef Listing = ({String symbol, String name, String exchange});

/// Reads a chart response; null when Yahoo has no price for it.
Quote? readMeta(Object? json) {
  final chart = json is Map ? json['chart'] : null;
  final result = chart is Map ? chart['result'] : null;
  final first = result is List && result.isNotEmpty ? result.first : null;
  final m = first is Map ? first['meta'] as Map? : null;
  if (m == null || m['regularMarketPrice'] is! num) return null;
  var price = (m['regularMarketPrice'] as num).toDouble();
  var prev = ((m['chartPreviousClose'] ?? m['previousClose']) as num?)?.toDouble();
  var currency = (m['currency'] as String?) ?? 'USD';
  // London quotes in pence.
  if (currency == 'GBp' || currency == 'GBX') {
    price /= 100;
    prev = prev == null ? null : prev / 100;
    currency = 'GBP';
  }
  return (price: price, prev: prev, currency: currency, time: (((m['regularMarketTime'] as num?) ?? 0) * 1000).toInt(), name: (m['shortName'] ?? m['longName']) as String?);
}

final _searchFilter = <String, bool Function(Map)>{
  'saham': (x) => x['exchange'] == 'JKT' && RegExp(r'\.JK$').hasMatch('${x['symbol']}'),
  'saham_luar': (x) => (x['quoteType'] == 'EQUITY' || x['quoteType'] == 'ETF') && x['exchange'] != 'JKT',
  'kripto': (x) => x['quoteType'] == 'CRYPTOCURRENCY' && RegExp(r'-USD$').hasMatch('${x['symbol']}'),
};

class Quotes {
  Quotes(this._client);
  final http.Client _client;

  /// The app's instance; tests swap in one with a fake client.
  static Quotes instance = Quotes(http.Client());

  Future<Object?> _get(String path) async {
    final r = await _client.get(Uri.parse('$_yahoo$path')).timeout(const Duration(seconds: 15));
    if (r.statusCode == 404) return null;
    if (r.statusCode >= 400) throw http.ClientException('http ${r.statusCode}');
    return jsonDecode(r.body);
  }

  /// {yahooSymbol: quote or null (unknown symbol)}. Throws when Yahoo cannot be reached at all.
  Future<Map<String, Quote?>> fetchQuotes(Iterable<String> symbols) async {
    final list = symbols.toSet().toList();
    if (list.isEmpty) return {};
    final out = <String, Quote?>{};
    var failed = 0;
    await Future.wait(
      list.map((s) async {
        try {
          out[s] = readMeta(await _get('/v8/finance/chart/${Uri.encodeComponent(s)}?range=1d&interval=1d'));
        } catch (_) {
          failed++;
        }
      }),
    );
    if (failed == list.length) throw http.ClientException('unreachable');
    return out;
  }

  /// Market listings matching a code or company name, at most 8, in the stored code form.
  Future<List<Listing>> searchSymbols(String type, String text) async {
    final q = text.trim();
    final keep = _searchFilter[type];
    if (q.length < 2 || keep == null) return const [];
    final json = await _get('/v1/finance/search?q=${Uri.encodeComponent(q)}&quotesCount=20&newsCount=0&listsCount=0');
    final found = json is Map ? (json['quotes'] as List?) ?? const [] : const [];
    final seen = <String>{};
    final out = <Listing>[];
    for (final x in found) {
      if (x is! Map || x['symbol'] == null || !keep(x)) continue;
      final symbol = cleanSymbol(type, x['symbol']);
      if (!seen.add(symbol)) continue;
      final name = '${x['longname'] ?? x['shortname'] ?? ''}'.replaceAll(RegExp(r'\s+USD$'), '').trim();
      out.add((symbol: symbol, name: name, exchange: type == 'kripto' ? '' : '${x['exchDisp'] ?? x['exchange'] ?? ''}'));
      if (out.length == 8) break;
    }
    return out;
  }

  /// The current price per unit in [main] of every holding that follows the market, by holding id.
  /// Gold is quoted per troy ounce and held in grams.
  Future<Map<String, HoldingQuote>> quoteHoldings(List<Rec> holdings, String main) async {
    final syms = {
      for (final h in holdings)
        if (yahooSymbol(h) != null) h['id'] as String: yahooSymbol(h)!,
    };
    final quotes = await fetchQuotes(syms.values);
    final fxNeeded = {
      for (final q in quotes.values)
        if (q != null && q.currency != main) '${q.currency}$main=X',
    };
    final fx = fxNeeded.isEmpty ? <String, Quote?>{} : await fetchQuotes(fxNeeded);
    final out = <String, HoldingQuote>{};
    for (final h in holdings) {
      final q = quotes[syms[h['id']]];
      if (q == null) continue;
      final rate = q.currency == main ? 1.0 : fx['${q.currency}$main=X']?.price;
      if (rate == null || rate == 0) continue;
      final perUnit = h['type'] == 'emas' ? 1 / _troyOunceGrams : 1.0;
      out[h['id'] as String] = (
        price: q.price * rate * perUnit,
        native: q.price * perUnit,
        currency: q.currency,
        changePct: q.prev != null && q.prev != 0 ? (q.price - q.prev!) / q.prev! * 100 : null,
        time: q.time,
        name: h['type'] == 'kripto' && q.name != null ? q.name!.replaceAll(RegExp(r'\s+USD$'), '') : q.name, // "Bitcoin USD" → "Bitcoin"
      );
    }
    return out;
  }
}
