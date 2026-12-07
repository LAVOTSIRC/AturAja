import 'dart:convert';

import 'package:http/http.dart' as http;

/// Kegagalan saat mengambil kurs, dengan pesan yang siap ditampilkan.
class ExchangeRateException implements Exception {
  final String message;

  const ExchangeRateException(this.message);

  @override
  String toString() => message;
}

/// Mengambil kurs mata uang dari API publik Frankfurter (tanpa API key).
///
/// Contoh respons: `{"amount":1.0,"base":"USD","rates":{"IDR":18407}}`.
class ExchangeRateService {
  static const String _host = 'api.frankfurter.dev';

  final http.Client _client;

  ExchangeRateService({http.Client? client})
    : _client = client ?? http.Client();

  /// Kurs 1 [from] dalam satuan [to].
  Future<double> fetchRate({String from = 'USD', String to = 'IDR'}) async {
    final Uri uri = Uri.https(_host, '/v1/latest', <String, String>{
      'base': from,
      'symbols': to,
    });
    try {
      final http.Response response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw ExchangeRateException(
          'Server kurs menjawab ${response.statusCode}.',
        );
      }
      return _parseRate(response.body, to);
    } on ExchangeRateException {
      rethrow;
    } catch (_) {
      throw const ExchangeRateException(
        'Tidak bisa mengambil kurs. Periksa koneksi internet.',
      );
    }
  }

  double _parseRate(String body, String to) {
    final Object? decoded = jsonDecode(body);
    final Object? rates = decoded is Map<String, dynamic>
        ? decoded['rates']
        : null;
    final Object? rate = rates is Map<String, dynamic> ? rates[to] : null;
    if (rate is! num) {
      throw const ExchangeRateException('Format data kurs tidak dikenali.');
    }
    return rate.toDouble();
  }

  void dispose() => _client.close();
}
