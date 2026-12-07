import 'package:aturaja/utils/snackbar_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpTrigger(
    WidgetTester tester,
    void Function(BuildContext context) onPressed,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) {
              return TextButton(
                onPressed: () => onPressed(context),
                child: const Text('Tampilkan'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Tampilkan'));
    await tester.pumpAndSettle();
  }

  testWidgets('menampilkan snackbar sukses', (WidgetTester tester) async {
    await pumpTrigger(
      tester,
      (BuildContext context) =>
          showSuccessSnackBar(context, 'Perubahan berhasil disimpan.'),
    );

    expect(find.text('Perubahan berhasil disimpan.'), findsOneWidget);
  });

  testWidgets('menampilkan snackbar error', (WidgetTester tester) async {
    await pumpTrigger(
      tester,
      (BuildContext context) =>
          showErrorSnackBar(context, 'Terjadi kesalahan saat menyimpan.'),
    );

    expect(find.text('Terjadi kesalahan saat menyimpan.'), findsOneWidget);
  });

  testWidgets('snackbar informasi cepat hilang sesuai kInfoSnackBarDuration', (
    WidgetTester tester,
  ) async {
    await pumpTrigger(
      tester,
      (BuildContext context) =>
          showInfoSnackBar(context, 'Info singkat tersimpan.'),
    );

    expect(find.text('Info singkat tersimpan.'), findsOneWidget);

    await tester.pump(kInfoSnackBarDuration);
    await tester.pumpAndSettle();

    expect(find.text('Info singkat tersimpan.'), findsNothing);
  });

  testWidgets('snackbar urungkan dapat disingkirkan dengan swipe ke samping', (
    WidgetTester tester,
  ) async {
    await pumpTrigger(
      tester,
      (BuildContext context) => showActionSnackBar(
        context,
        message: 'Transaksi dihapus',
        actionLabel: 'Urungkan',
        onAction: () {},
      ),
    );

    expect(find.text('Transaksi dihapus'), findsOneWidget);

    await tester.drag(find.text('Transaksi dihapus'), const Offset(200, 0));
    await tester.pumpAndSettle();

    expect(find.text('Transaksi dihapus'), findsNothing);
  });

  testWidgets('snackbar urungkan dapat disingkirkan dengan swipe ke bawah', (
    WidgetTester tester,
  ) async {
    await pumpTrigger(
      tester,
      (BuildContext context) => showActionSnackBar(
        context,
        message: 'Transaksi dihapus',
        actionLabel: 'Urungkan',
        onAction: () {},
      ),
    );

    expect(find.text('Transaksi dihapus'), findsOneWidget);

    await tester.drag(find.text('Transaksi dihapus'), const Offset(0, 120));
    await tester.pumpAndSettle();

    expect(find.text('Transaksi dihapus'), findsNothing);
  });

  testWidgets('tombol Urungkan pada snackbar aksi memanggil callback', (
    WidgetTester tester,
  ) async {
    bool undone = false;
    await pumpTrigger(
      tester,
      (BuildContext context) => showActionSnackBar(
        context,
        message: 'Transaksi dihapus',
        actionLabel: 'Urungkan',
        onAction: () => undone = true,
      ),
    );

    await tester.tap(find.text('Urungkan'));
    await tester.pumpAndSettle();

    expect(undone, isTrue);
  });
}
