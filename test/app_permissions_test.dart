import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aturaja/providers/app_provider.dart';
import 'package:aturaja/screens/scan_screen.dart';
import 'package:aturaja/services/app_permissions_service.dart';
import 'package:aturaja/services/receipt_camera.dart';
import 'package:aturaja/theme/theme_scope.dart';

void main() {
  group('AppPermissionsService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('meminta izin kamera lalu notifikasi satu kali saat awal', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> order = <String>[];

      final AppPermissionsService service = AppPermissionsService(
        preferences: prefs,
        isSupportedPlatformOverride: true,
        requestCameraOverride: () async => order.add('camera'),
        requestNotificationOverride: () async => order.add('notification'),
      );

      final bool firstRun = await service.requestInitialPermissionsIfNeeded();
      final bool secondRun = await service.requestInitialPermissionsIfNeeded();

      expect(firstRun, isTrue);
      expect(secondRun, isFalse);
      expect(order, <String>['camera', 'notification']);
      expect(prefs.getBool(AppPermissionsService.requestedKey), isTrue);
    });

    test('tidak meminta izin pada platform yang tidak didukung', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      int calls = 0;

      final AppPermissionsService service = AppPermissionsService(
        preferences: prefs,
        isSupportedPlatformOverride: false,
        requestCameraOverride: () async => calls++,
        requestNotificationOverride: () async => calls++,
      );

      final bool ran = await service.requestInitialPermissionsIfNeeded();

      expect(ran, isFalse);
      expect(calls, 0);
      expect(prefs.getBool(AppPermissionsService.requestedKey), isNull);
    });

    test('tidak memicu permintaan ganda saat masih berjalan', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Completer<void> cameraGate = Completer<void>();
      int cameraCalls = 0;

      final AppPermissionsService service = AppPermissionsService(
        preferences: prefs,
        isSupportedPlatformOverride: true,
        requestCameraOverride: () async {
          cameraCalls++;
          await cameraGate.future;
        },
        requestNotificationOverride: () async {},
      );

      final Future<bool> f1 = service.requestInitialPermissionsIfNeeded();
      final Future<bool> f2 = service.requestInitialPermissionsIfNeeded();
      cameraGate.complete();

      expect(await f1, isTrue);
      expect(await f2, isFalse);
      expect(cameraCalls, 1);
    });
  });

  group('ScanScreen penolakan izin kamera', () {
    tearDown(() {
      ReceiptCamera.debugPermissionOverride = null;
      ReceiptCamera.debugCaptureOverride = null;
      ReceiptCamera.debugPickGalleryOverride = null;
    });

    Future<void> openScanFromHost(WidgetTester tester) async {
      final AppProvider app = AppProvider.inMemory();
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: app,
          child: ThemeScope(
            controller: app.theme,
            child: MaterialApp(
              home: Builder(
                builder: (BuildContext context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ScanScreen(),
                          ),
                        );
                      },
                      child: const Text('Buka Scan'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka Scan'));
      await tester.pump();
    }

    testWidgets(
      'menutup halaman kamera saat izin ditolak dan tidak meminta ulang',
      (WidgetTester tester) async {
        int permissionRequests = 0;
        ReceiptCamera.debugPermissionOverride = () async {
          permissionRequests++;
          throw const ReceiptCameraException(
            'Izin kamera diperlukan untuk memindai struk.',
            permissionDenied: true,
          );
        };

        await openScanFromHost(tester);
        // Simulasikan siklus hidup Android saat dialog izin sistem muncul & ditutup.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(permissionRequests, 1);
        expect(find.byType(ScanScreen), findsNothing);
        expect(find.text('Buka Scan'), findsOneWidget);
        expect(
          find.text('Izin kamera diperlukan untuk memindai struk.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'menutup halaman kamera dan menampilkan aksi Pengaturan saat diblokir permanen',
      (WidgetTester tester) async {
        ReceiptCamera.debugPermissionOverride = () async {
          throw const ReceiptCameraException(
            'Izin kamera diblokir. Buka pengaturan aplikasi untuk mengaktifkannya.',
            permissionDenied: true,
            permanentlyDenied: true,
          );
        };

        await openScanFromHost(tester);
        await tester.pumpAndSettle();

        expect(find.byType(ScanScreen), findsNothing);
        expect(find.text('Izin kamera diblokir permanen.'), findsOneWidget);
        expect(find.text('Pengaturan'), findsOneWidget);
      },
    );
  });
}
