import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:aturaja/data/models.dart';
import 'package:aturaja/providers/app_provider.dart';
import 'package:aturaja/screens/finance_screen.dart';
import 'package:aturaja/screens/home_screen.dart';
import 'package:aturaja/screens/task_screen.dart';
import 'package:aturaja/theme/theme_scope.dart';

List<TransactionItem> _buildManyTransactions(int count) {
  final DateTime base = DateTime(2026, 12, 5, 12, 0);
  return List<TransactionItem>.generate(count, (int index) {
    final int num = index + 1;
    final bool isIncome = num % 5 == 0;
    return TransactionItem(
      id: 'tx-$num',
      label: isIncome ? 'Beasiswa #$num' : 'Belanja Harian #$num',
      amount: isIncome ? 100000 : -15000,
      cat: isIncome ? 'income' : 'food',
      time: '10:00',
      date: 'Hari ini',
      createdAt: base.subtract(Duration(minutes: index)),
    );
  });
}

List<TaskItem> _buildManyTasks(int count) {
  final DateTime base = DateTime.now().add(const Duration(days: 2));
  return List<TaskItem>.generate(count, (int index) {
    final int num = index + 1;
    return TaskItem(
      id: 'task-$num',
      title: 'Tugas Kuliah #$num',
      categories: const <String>['Tugas Kuliah'],
      deadline: '2 hari lagi',
      dueDate: base.add(Duration(hours: index)),
    );
  });
}

Future<void> _pumpWithApp(
  WidgetTester tester,
  AppProvider app,
  Widget child,
) async {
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
  group('FinanceScreen pencarian, filter, dan paginasi', () {
    testWidgets('mencari transaksi berdasarkan label dan memfilter tipe', (
      WidgetTester tester,
    ) async {
      final AppProvider app = AppProvider.inMemory(
        transactions: const <TransactionItem>[
          TransactionItem(
            id: 'tx-1',
            label: 'Kopi Susu',
            amount: -22000,
            cat: 'food',
            time: '09:00',
          ),
          TransactionItem(
            id: 'tx-2',
            label: 'Uang Saku Bulanan',
            amount: 500000,
            cat: 'income',
            time: '08:00',
          ),
          TransactionItem(
            id: 'tx-3',
            label: 'Ojek Kampus',
            amount: -12000,
            cat: 'transport',
            time: '07:30',
          ),
        ],
      );

      await _pumpWithApp(tester, app, FinanceScreen(onScan: () {}));

      // Scroll ke kotak pencarian
      final Finder searchField = find.widgetWithText(
        TextField,
        'Cari pemasukan atau pengeluaran...',
      );
      await tester.scrollUntilVisible(
        searchField,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(searchField, 'Kopi');
      await tester.pumpAndSettle();

      expect(find.text('1 transaksi'), findsOneWidget);
      expect(find.text('Kopi Susu'), findsOneWidget);
      expect(find.text('Uang Saku Bulanan'), findsNothing);

      // Reset pencarian, lalu filter tipe Pemasukan
      await tester.tap(find.byTooltip('Hapus pencarian'));
      await tester.pumpAndSettle();
      expect(find.text('3 transaksi'), findsOneWidget);

      await tester.tap(find.byTooltip('Filter transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tipe · Semua (3)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pemasukan (1)').last);
      await tester.pumpAndSettle();

      expect(find.text('1 transaksi'), findsOneWidget);
      expect(find.text('Uang Saku Bulanan'), findsOneWidget);
      expect(find.text('Kopi Susu'), findsNothing);
    });

    testWidgets('mempaginasi riwayat saat transaksi lebih dari 10 item', (
      WidgetTester tester,
    ) async {
      final AppProvider app = AppProvider.inMemory(
        transactions: _buildManyTransactions(15),
      );

      await _pumpWithApp(tester, app, FinanceScreen(onScan: () {}));

      final Finder showMore = find.text('Tampilkan lebih banyak (5 tersisa)');
      await tester.scrollUntilVisible(
        showMore,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Menampilkan 10 dari 15 transaksi'), findsOneWidget);
      expect(find.text('Beasiswa #15'), findsNothing);

      await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tap(showMore);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Ringkas'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(find.text('Menampilkan 15 dari 15 transaksi'), findsOneWidget);
      expect(find.text('Beasiswa #15'), findsOneWidget);

      await tester.tap(find.text('Ringkas'));
      await tester.pumpAndSettle();
      expect(find.text('Menampilkan 10 dari 15 transaksi'), findsOneWidget);
    });
  });

  group('TaskScreen swipe-to-reveal hapus dan paginasi', () {
    testWidgets(
      'swipe ke kiri membuka tombol sampah tanpa langsung menghapus tugas',
      (WidgetTester tester) async {
        String? deletedId;
        final List<TaskItem> tasks = _buildManyTasks(2);
        final AppProvider app = AppProvider.inMemory(tasks: tasks);

        await _pumpWithApp(
          tester,
          app,
          TaskScreen(
            tasks: tasks,
            nextTaskId: 'task-new',
            onDeleteTask: (String id) => deletedId = id,
          ),
        );

        final Finder firstTask = find.text('Tugas Kuliah #1');
        expect(firstTask, findsOneWidget);

        // Swipe ke kiri: tidak boleh langsung terhapus
        await tester.drag(firstTask, const Offset(-120, 0));
        await tester.pumpAndSettle();

        expect(deletedId, isNull);
        expect(find.text('Tugas Kuliah #1'), findsOneWidget);

        // Tekan tombol sampah yang muncul -> dialog konfirmasi muncul
        await tester.tap(find.byTooltip('Hapus tugas Tugas Kuliah #1'));
        await tester.pumpAndSettle();

        expect(find.text('Hapus Tugas?'), findsOneWidget);
        expect(deletedId, isNull);

        // Konfirmasi hapus -> baru memanggil onDeleteTask
        await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
        await tester.pumpAndSettle();

        expect(deletedId, 'task-1');
      },
    );

    testWidgets('mempaginasi daftar tugas saat lebih dari 10 item', (
      WidgetTester tester,
    ) async {
      final List<TaskItem> tasks = _buildManyTasks(14);
      final AppProvider app = AppProvider.inMemory(tasks: tasks);

      await _pumpWithApp(
        tester,
        app,
        TaskScreen(tasks: tasks, nextTaskId: 'task-new'),
      );

      final Finder showMore = find.text('Tampilkan lebih banyak (4 tersisa)');
      await tester.scrollUntilVisible(
        showMore,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Menampilkan 10 dari 14 tugas'), findsOneWidget);
      expect(find.text('Tugas Kuliah #14'), findsNothing);

      await tester.tap(showMore);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Ringkas'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Menampilkan 14 dari 14 tugas'), findsOneWidget);
      expect(find.text('Tugas Kuliah #14'), findsOneWidget);
    });
  });

  group('HomeScreen ringkasan daftar terbatas', () {
    testWidgets('hanya menampilkan 3 transaksi terbaru dan info sisanya', (
      WidgetTester tester,
    ) async {
      bool openedFinance = false;
      final AppProvider app = AppProvider.inMemory(
        transactions: _buildManyTransactions(15),
      );

      await _pumpWithApp(
        tester,
        app,
        HomeScreen(
          onScan: () {},
          onAddTask: () {},
          onBrainDump: () {},
          onViewFinance: () => openedFinance = true,
        ),
      );

      final Finder moreBanner = find.text(
        '+12 transaksi lainnya · Lihat semua',
      );
      await tester.scrollUntilVisible(
        moreBanner,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(moreBanner, findsOneWidget);
      expect(find.text('Belanja Harian #1'), findsOneWidget);
      expect(find.text('Belanja Harian #4'), findsNothing);

      await tester.tap(moreBanner);
      await tester.pumpAndSettle();
      expect(openedFinance, isTrue);
    });
  });
}
