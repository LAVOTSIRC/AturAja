import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:aturaja/screens/exchange_rate_screen.dart';
import 'package:aturaja/services/exchange_rate_service.dart';
import 'package:aturaja/theme/theme_scope.dart';

ExchangeRateService _serviceReturning(http.Response response) {
  return ExchangeRateService(
    client: MockClient((http.Request request) async => response),
  );
}

void main() {
  group('ExchangeRateService', () {
    test('mengurai kurs dari respons Frankfurter', () async {
      late Uri requested;
      final ExchangeRateService service = ExchangeRateService(
        client: MockClient((http.Request request) async {
          requested = request.url;
          return http.Response(
            '{"amount":1.0,"base":"USD","date":"2026-12-04","rates":{"IDR":18407}}',
            200,
          );
        }),
      );

      final double rate = await service.fetchRate();

      expect(rate, 18407);
      expect(requested.host, 'api.frankfurter.dev');
      expect(requested.queryParameters, {'base': 'USD', 'symbols': 'IDR'});
    });

    test('melempar ExchangeRateException untuk status bukan 200', () async {
      final ExchangeRateService service = _serviceReturning(
        http.Response('error', 500),
      );
      expect(service.fetchRate(), throwsA(isA<ExchangeRateException>()));
    });

    test('melempar ExchangeRateException untuk format tak dikenal', () async {
      final ExchangeRateService service = _serviceReturning(
        http.Response('{"rates":{}}', 200),
      );
      expect(service.fetchRate(), throwsA(isA<ExchangeRateException>()));
    });

    test('mengubah kegagalan jaringan menjadi pesan yang ramah', () async {
      final ExchangeRateService service = ExchangeRateService(
        client: MockClient((http.Request request) async {
          throw http.ClientException('offline');
        }),
      );
      await expectLater(
        service.fetchRate(),
        throwsA(
          isA<ExchangeRateException>().having(
            (ExchangeRateException e) => e.message,
            'message',
            contains('koneksi'),
          ),
        ),
      );
    });
  });

  group('ExchangeRateScreen', () {
    Future<void> pump(WidgetTester tester, ExchangeRateService service) async {
      final ThemeController theme = ThemeController();
      await tester.pumpWidget(
        ThemeScope(
          controller: theme,
          child: MaterialApp(home: ExchangeRateScreen(service: service)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('menampilkan hasil konversi ke Rupiah', (
      WidgetTester tester,
    ) async {
      await pump(
        tester,
        _serviceReturning(http.Response('{"rates":{"IDR":18000}}', 200)),
      );

      expect(find.text('Rp18.000'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '2');
      await tester.pump();
      expect(find.text('Rp36.000'), findsOneWidget);
    });

    testWidgets('menampilkan pesan error dan tombol coba lagi', (
      WidgetTester tester,
    ) async {
      await pump(tester, _serviceReturning(http.Response('x', 503)));

      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.textContaining('503'), findsOneWidget);
    });
  });
}
