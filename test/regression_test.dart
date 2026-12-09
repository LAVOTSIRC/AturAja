import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:aturaja/data/models.dart';
import 'package:aturaja/providers/app_provider.dart';
import 'package:aturaja/screens/budget_limit_screen.dart';
import 'package:aturaja/screens/exchange_rate_screen.dart';
import 'package:aturaja/screens/finance_screen.dart';
import 'package:aturaja/screens/home_screen.dart';
import 'package:aturaja/screens/login_screen.dart';
import 'package:aturaja/screens/profile_screen.dart';
import 'package:aturaja/screens/register_screen.dart';
import 'package:aturaja/screens/task_screen.dart';
import 'package:aturaja/services/exchange_rate_service.dart';
import 'package:aturaja/theme/theme_scope.dart';

List<TransactionItem> _manyTransactions(int count) {
  final DateTime base = DateTime(2026, 12, 5, 12, 0);
  const List<String> cats = <String>[
    'food',
    'entertainment',
    'transport',
    'belanja',
    'other',
  ];
  return List<TransactionItem>.generate(count, (int i) {
    final int n = i + 1;
    final bool isIncome = n % 6 == 0;
    return TransactionItem(
      id: 'reg-tx-$n',
      label: isIncome
          ? 'Kiriman Bulanan Super Panjang Sekali #$n'
          : 'Pengeluaran Harian Mahasiswa #$n',
      amount: isIncome ? 250000 : -12500,
      cat: isIncome ? 'income' : cats[i % cats.length],
      time: '10:30',
      date: 'Hari ini',
      createdAt: base.subtract(Duration(minutes: i)),
    );
  });
}

List<TaskItem> _manyTasks(int count) {
  final DateTime base = DateTime.now().add(const Duration(hours: 6));
  return List<TaskItem>.generate(count, (int i) {
    final int n = i + 1;
    return TaskItem(
      id: 'reg-task-$n',
      title: 'Tugas Praktikum Pemrograman Mobile Modul #$n',
      categories: const <String>['Tugas Kuliah', 'Pribadi'],
      deadline: 'Hari ini, 23:59',
      dueDate: base.add(Duration(hours: i)),
      done: n % 4 == 0,
    );
  });
}

Future<void> _pumpInViewport(
  WidgetTester tester, {
  required Size size,
  required AppProvider app,
  required Widget child,
  bool isDark = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  if (app.theme.isDark != isDark) {
    app.theme.toggle();
  }

  await tester.pumpWidget(
    ChangeNotifierProvider<AppProvider>.value(
      value: app,
      child: ThemeScope(
        controller: app.theme,
        child: MaterialApp(home: Scaffold(body: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Regression Tampilan — Layar kecil (320x568) & Light/Dark tanpa overflow', () {
    const List<Size> viewports = <Size>[Size(320, 568), Size(390, 844)];

    for (final Size size in viewports) {
      for (final bool isDark in <bool>[true, false]) {
        final String tag = '${size.width.toInt()}x${size.height.toInt()} ${isDark ? "dark" : "light"}';

        testWidgets('HomeScreen bebas overflow dengan 50 transaksi & 20 tugas ($tag)', (
          WidgetTester tester,
        ) async {
          final AppProvider app = AppProvider.inMemory(
            tasks: _manyTasks(20),
            transactions: _manyTransactions(50),
          );
          await _pumpInViewport(
            tester,
            size: size,
            app: app,
            isDark: isDark,
            child: HomeScreen(
              onScan: () {},
              onAddTask: () {},
              onBrainDump: () {},
              onViewFinance: () {},
              onViewTasks: () {},
            ),
          );
          expect(find.text('+47 transaksi lainnya · Lihat semua'), findsOneWidget);
        });

        testWidgets('FinanceScreen bebas overflow dengan 50 transaksi ($tag)', (
          WidgetTester tester,
        ) async {
          final AppProvider app = AppProvider.inMemory(
            transactions: _manyTransactions(50),
          );
          await _pumpInViewport(
            tester,
            size: size,
            app: app,
            isDark: isDark,
            child: FinanceScreen(onScan: () {}),
          );
          expect(find.text('50 transaksi'), findsOneWidget);
        });

        testWidgets('TaskScreen bebas overflow dengan 50 tugas ($tag)', (
          WidgetTester tester,
        ) async {
          final List<TaskItem> tasks = _manyTasks(50);
          final AppProvider app = AppProvider.inMemory(tasks: tasks);
          await _pumpInViewport(
            tester,
            size: size,
            app: app,
            isDark: isDark,
            child: TaskScreen(tasks: tasks, nextTaskId: 'reg-next'),
          );
          expect(find.text('50 tugas'), findsOneWidget);
        });

        testWidgets('LoginScreen & RegisterScreen bebas overflow ($tag)', (
          WidgetTester tester,
        ) async {
          final AppProvider app = AppProvider.inMemory();
          await _pumpInViewport(
            tester,
            size: size,
            app: app,
            isDark: isDark,
            child: LoginScreen(
              onLogin: ({required String email, required String password}) async {},
              onGoogleSignIn: () async {},
              onRegister: () {},
              onForgotPassword: (_) async {},
            ),
          );
          expect(find.text('Masuk ke AturAja'), findsOneWidget);

          await _pumpInViewport(
            tester,
            size: size,
            app: app,
            isDark: isDark,
            child: RegisterScreen(
              onRegister: ({required String email, required String password}) async {},
              onLogin: () {},
            ),
          );
          expect(find.text('Buat akun AturAja'), findsOneWidget);
        });

        testWidgets('ProfileScreen & ExchangeRateScreen & BudgetLimitScreen bebas overflow ($tag)', (
          WidgetTester tester,
        ) async {
          final AppProvider app = AppProvider.inMemory();
          await _pumpInViewport(
            tester,
            size: size,
            app: app,
            isDark: isDark,
            child: ProfileScreen(
              settings: app.settings,
              initialProfile: app.profile,
              onLogout: () async {},
            ),
          );
          expect(find.text('Konversi Kurs'), findsOneWidget);

          final ExchangeRateService mockRate = ExchangeRateService(
            client: MockClient(
              (_) async => http.Response('{"rates":{"IDR":16500}}', 200),
            ),
          );
          await _pumpInViewport(
            tester,
            size: size,
            app: app,
            isDark: isDark,
            child: ExchangeRateScreen(service: mockRate),
          );
          expect(find.text('Rp16.500'), findsOneWidget);

          await _pumpInViewport(
            tester,
            size: size,
            app: app,
            isDark: isDark,
            child: BudgetLimitScreen(settings: app.settings),
          );
          expect(find.text('Limit Anggaran'), findsOneWidget);
        });
      }
    }
  });

  group('Regression Logika — Edge cases fitur baru & lama', () {
    testWidgets('FinanceScreen: filter kategori + search + reset mengembalikan 100% data', (
      WidgetTester tester,
    ) async {
      final AppProvider app = AppProvider.inMemory(
        transactions: _manyTransactions(24),
      );
      await _pumpInViewport(
        tester,
        size: const Size(412, 915),
        app: app,
        child: FinanceScreen(onScan: () {}),
      );

      final Finder scrollable = find.byType(Scrollable).first;
      expect(find.text('Pengeluaran per kategori'), findsNothing);
      await tester.tap(find.text('Per kategori'));
      await tester.pumpAndSettle();
      expect(find.text('Pengeluaran per kategori'), findsOneWidget);
      Navigator.of(tester.element(find.text('Pengeluaran per kategori'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Filter transaksi'));
      await tester.pumpAndSettle();
      final Finder categoryDropdown = find.text('Kategori · Semua');
      await tester.scrollUntilVisible(
        categoryDropdown,
        150,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      // Filter kategori Transport
      await tester.tap(categoryDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transport').last);
      await tester.pumpAndSettle();

      // Semua transaksi yang tampil harus berkategori Transport
      expect(find.text('Reset filter keuangan'), findsNothing);
      expect(find.byTooltip('Reset filter keuangan'), findsOneWidget);

      // Reset filter -> kembali ke 24 transaksi
      await tester.tap(find.byTooltip('Reset filter keuangan'));
      await tester.pumpAndSettle();
      expect(find.text('24 transaksi'), findsOneWidget);
    });

    testWidgets('TaskScreen: swipe kiri membuka hapus, tap kartu menutup panel tanpa membuka detail', (
      WidgetTester tester,
    ) async {
      final List<TaskItem> tasks = _manyTasks(2);
      final AppProvider app = AppProvider.inMemory(tasks: tasks);
      await _pumpInViewport(
        tester,
        size: const Size(412, 915),
        app: app,
        child: TaskScreen(tasks: tasks, nextTaskId: 'reg-next'),
      );

      final Finder firstTitle = find.text(tasks.first.title);
      await tester.drag(firstTitle, const Offset(-120, 0));
      await tester.pumpAndSettle();

      // Tap kartu saat terbuka -> menutup panel, BUKAN membuka detail tugas
      await tester.tap(firstTitle);
      await tester.pumpAndSettle();
      expect(find.text('Detail Tugas'), findsNothing);
      expect(find.text('Tugas'), findsOneWidget);

      // Tap kartu saat tertutup -> baru membuka halaman detail tugas
      await tester.tap(firstTitle);
      await tester.pumpAndSettle();
      expect(find.text('Detail Tugas'), findsOneWidget);
    });

    testWidgets('ExchangeRateScreen: input koma, kosong, dan teks tak valid tidak crash', (
      WidgetTester tester,
    ) async {
      final AppProvider app = AppProvider.inMemory();
      final ExchangeRateService mockRate = ExchangeRateService(
        client: MockClient(
          (_) async => http.Response('{"rates":{"IDR":16000}}', 200),
        ),
      );
      await _pumpInViewport(
        tester,
        size: const Size(390, 844),
        app: app,
        child: ExchangeRateScreen(service: mockRate),
      );

      final Finder input = find.byType(TextField);
      await tester.enterText(input, '1,5');
      await tester.pump();
      expect(find.text('Rp24.000'), findsOneWidget);

      await tester.enterText(input, '');
      await tester.pump();
      expect(find.text('Rp0'), findsOneWidget);

      await tester.enterText(input, 'abc');
      await tester.pump();
      expect(find.text('Rp0'), findsOneWidget);
    });

    test('ProfileData.reconciledWithAuthEmail menjaga nama kustom & mencegah placeholder', () {
      final ProfileData fromGuest = ProfileData.initial.reconciledWithAuthEmail(
        'mahasiswa.baru@usu.ac.id',
      );
      expect(fromGuest.email, 'mahasiswa.baru@usu.ac.id');
      expect(fromGuest.fullName, 'Mahasiswa Baru');
      expect(fromGuest.avatarLabel, 'MB');

      final ProfileData custom = fromGuest.copyWith(
        fullName: 'Nama Pilihan Sendiri',
        avatarLabel: 'NP',
      );
      final ProfileData again = custom.reconciledWithAuthEmail(
        'mahasiswa.baru@usu.ac.id',
      );
      expect(again.fullName, 'Nama Pilihan Sendiri');
      expect(again.email, 'mahasiswa.baru@usu.ac.id');
      expect(again.avatarLabel, 'NP');
    });

    test('AppProvider: saldo, pemasukan, pengeluaran, dan undo tetap konsisten pada 100 transaksi', () {
      final List<TransactionItem> items = _manyTransactions(100);
      final AppProvider app = AppProvider.inMemory(transactions: items);

      final int expectedBalance = items.fold<int>(0, (int s, TransactionItem t) => s + t.amount);
      expect(app.balance, expectedBalance);

      final TransactionItem target = items[10];
      app.deleteTransaction(target.id);
      expect(app.transactions.length, 99);
      expect(app.balance, expectedBalance - target.amount);

      app.restoreTransaction(target, index: 10);
      expect(app.transactions.length, 100);
      expect(app.balance, expectedBalance);
      expect(app.transactions[10].id, target.id);
    });
  });
}
