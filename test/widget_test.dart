// Basic smoke test for the AturAja app: verifies the splash screen shows
// the app name on launch.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:aturaja/data/cloud_repository.dart';
import 'package:aturaja/data/models.dart';
import 'package:aturaja/data/settings_controller.dart';
import 'package:aturaja/main.dart';
import 'package:aturaja/providers/app_provider.dart';
import 'package:aturaja/providers/auth_provider.dart';
import 'package:aturaja/theme/app_colors.dart';
import 'package:aturaja/screens/brain_dump_finance_screen.dart';
import 'package:aturaja/screens/finance_screen.dart';
import 'package:aturaja/screens/home_screen.dart';
import 'package:aturaja/screens/login_screen.dart';
import 'package:aturaja/screens/main_shell.dart';
import 'package:aturaja/screens/profile_screen.dart';
import 'package:aturaja/screens/task_screen.dart';
import 'package:aturaja/services/receipt_camera.dart';
import 'package:aturaja/services/receipt_ocr_service.dart';
import 'package:aturaja/theme/theme_scope.dart';
import 'package:aturaja/widgets/quick_add_modal.dart';

import 'helpers/fake_app_lock_service.dart';
import 'helpers/fake_auth_service.dart';
import 'helpers/fake_cloud_repository.dart';
import 'helpers/fake_data_export_service.dart';

Future<AppProvider> pumpApp(
  WidgetTester tester, {
  String initialLocation = '/home',
  bool isLoggedIn = true,
  bool settle = true,
  List<TransactionItem>? transactions,
  CloudRepository? cloudRepository,
  FakeAppLockService? appLockService,
  FakeDataExportService? exportService,
  bool appLockEnabled = false,
}) async {
  final AppProvider app = AppProvider.inMemory(
    transactions: transactions,
    activeUserId: cloudRepository == null ? null : testAuthUser.uid,
    cloudRepository: cloudRepository,
  );
  app.settings.setBiometricLock(appLockEnabled);
  if (cloudRepository != null) {
    await app.connectCloud();
  }
  final FakeAuthService authService = FakeAuthService(
    initialUser: isLoggedIn ? testAuthUser : null,
  );
  final AuthProvider auth = AuthProvider(service: authService);
  await auth.initialize();
  addTearDown(() {
    auth.dispose();
    authService.dispose();
    app.dispose();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppProvider>.value(value: app),
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ThemeController>.value(value: app.theme),
        ChangeNotifierProvider<SettingsController>.value(value: app.settings),
      ],
      child: MyApp(
        initialLocation: initialLocation,
        appLockService: appLockService ?? FakeAppLockService(),
        exportService: exportService ?? FakeDataExportService(),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
  return app;
}

Future<void> pumpTaskBrainDump(
  WidgetTester tester, {
  required ValueChanged<TaskItem> onSave,
}) async {
  await tester.pumpWidget(
    ThemeScope(
      controller: ThemeController(),
      child: MaterialApp(
        home: TaskFormScreen(
          nextTaskId: 'test-task',
          onSave: onSave,
          enableBrainDump: true,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> pumpProfile(
  WidgetTester tester,
  SettingsController settings, {
  Future<void> Function()? onLogout,
}) async {
  await tester.pumpWidget(
    ThemeScope(
      controller: ThemeController(),
      child: MaterialApp(
        home: Scaffold(
          body: ProfileScreen(
            settings: settings,
            onLogout: onLogout ?? () async {},
          ),
        ),
      ),
    ),
  );
}

Future<void> openProfileSetting(WidgetTester tester, String label) async {
  final Finder row = find.text(label);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> returnFromSetting(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Kembali'));
  await tester.pumpAndSettle();
}

Finder textFieldWithLabel(String label) => find.byWidgetPredicate(
  (Widget widget) =>
      widget is TextField && widget.decoration?.labelText == label,
);

void main() {
  test('Home greeting follows the time of day', () {
    expect(greetingForHour(6), 'Selamat pagi');
    expect(greetingForHour(12), 'Selamat siang');
    expect(greetingForHour(16), 'Selamat sore');
    expect(greetingForHour(21), 'Selamat malam');
    expect(greetingForHour(2), 'Selamat malam');
  });

  testWidgets('Splash screen shows the AturAja logo text', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      initialLocation: '/splash',
      isLoggedIn: false,
      settle: false,
    );

    expect(find.textContaining('Atur'), findsWidgets);
    expect(find.textContaining('Aja'), findsWidgets);
  });

  testWidgets('App lock requires PIN on launch', (WidgetTester tester) async {
    final FakeAppLockService lockService = FakeAppLockService()..pin = '1234';
    await pumpApp(tester, appLockService: lockService, appLockEnabled: true);

    expect(find.text('AturAja terkunci'), findsOneWidget);
    await tester.enterText(textFieldWithLabel('PIN aplikasi'), '0000');
    await tester.tap(find.text('Buka dengan PIN'));
    await tester.pumpAndSettle();
    expect(find.text('PIN salah. Coba lagi.'), findsOneWidget);

    await tester.enterText(textFieldWithLabel('PIN aplikasi'), '1234');
    await tester.tap(find.text('Buka dengan PIN'));
    await tester.pumpAndSettle();
    expect(find.text('AturAja terkunci'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('AturAja terkunci'), findsOneWidget);
  });

  testWidgets('Home quick actions invoke matching callbacks', (
    WidgetTester tester,
  ) async {
    int scanCount = 0;
    int taskCount = 0;
    int brainCount = 0;
    final AppProvider app = AppProvider.inMemory();
    addTearDown(app.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider<AppProvider>.value(value: app)],
        child: ThemeScope(
          controller: app.theme,
          child: MaterialApp(
            home: HomeScreen(
              onScan: () => scanCount++,
              onAddTask: () => taskCount++,
              onBrainDump: () => brainCount++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Catat'), findsNothing);
    expect(find.text('Scan Struk'), findsOneWidget);
    expect(find.text('Brain Dump'), findsOneWidget);
    expect(find.text('Tambah Tugas'), findsOneWidget);
    expect(find.text('Anggaran'), findsNothing);

    await tester.tap(find.text('Scan Struk'));
    expect(scanCount, 1);
    await tester.tap(find.text('Brain Dump'));
    expect(brainCount, 1);
    await tester.tap(find.text('Tambah Tugas'));
    expect(taskCount, 1);
  });

  testWidgets('Theme toggle lives only on the profile page', (
    WidgetTester tester,
  ) async {
    final AppProvider app = await pumpApp(tester);
    final Finder shellScaffold = find
        .descendant(of: find.byType(MainShell), matching: find.byType(Scaffold))
        .first;

    expect(
      tester.widget<Scaffold>(shellScaffold).backgroundColor,
      AppColors.dark.shell,
    );
    expect(find.byTooltip('Ganti ke mode terang'), findsNothing);

    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ganti ke mode terang'));
    await tester.pumpAndSettle();

    expect(app.theme.isDark, isFalse);
    expect(
      tester.widget<Scaffold>(shellScaffold).backgroundColor,
      AppColors.light.shell,
    );
  });

  testWidgets('Theme toggle repaints the login surface', (
    WidgetTester tester,
  ) async {
    final AppProvider app = await pumpApp(
      tester,
      initialLocation: '/login',
      isLoggedIn: false,
    );
    final Finder loginScaffold = find
        .descendant(
          of: find.byType(LoginScreen),
          matching: find.byType(Scaffold),
        )
        .first;

    expect(
      tester.widget<Scaffold>(loginScaffold).backgroundColor,
      AppColors.dark.bg,
    );
    expect(find.byTooltip('Ganti ke mode gelap'), findsNothing);

    app.theme.toggle();
    await tester.pumpAndSettle();

    expect(
      tester.widget<Scaffold>(loginScaffold).backgroundColor,
      AppColors.light.bg,
    );
  });

  testWidgets('QuickAddModal defaults to quick mode', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ThemeScope(
        controller: ThemeController(),
        child: const MaterialApp(home: Scaffold(body: QuickAddModal())),
      ),
    );

    expect(find.text('Nominal dan deskripsi transaksi'), findsOneWidget);
    expect(find.text('Isi brain dump'), findsNothing);
  });

  testWidgets('QuickAddModal respects brain initial mode', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ThemeScope(
        controller: ThemeController(),
        child: const MaterialApp(
          home: Scaffold(body: QuickAddModal(initialMode: QuickAddMode.brain)),
        ),
      ),
    );

    expect(find.text('Isi brain dump'), findsOneWidget);
    expect(find.text('Nominal dan deskripsi transaksi'), findsNothing);
  });

  testWidgets('Quick add task updates the shared task list', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Tambah Tugas'));
    await tester.pumpAndSettle();

    expect(find.text('Tambah Tugas Baru'), findsOneWidget);
    expect(find.text('Form Manual'), findsNothing);
    expect(find.text('AI Brain Dump'), findsNothing);

    final Finder fields = find.byType(TextField);
    await tester.enterText(fields.first, 'Submit laporan');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Tugas'));
    await tester.pumpAndSettle();

    expect(find.text('Tugas berhasil ditambahkan.'), findsOneWidget);
    await tester.tap(find.byTooltip('Tugas'));
    await tester.pumpAndSettle();
    if (find.text('Submit laporan').evaluate().isEmpty) {
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
    }
    expect(find.text('Submit laporan'), findsOneWidget);
  });

  testWidgets('Task screen shows completion progress', (
    WidgetTester tester,
  ) async {
    final AppProvider app = await pumpApp(tester);
    await tester.tap(find.byTooltip('Tugas'));
    await tester.pumpAndSettle();

    final int done = app.tasks.where((TaskItem task) => task.done).length;
    final int total = app.tasks.length;
    final int percent = total == 0 ? 0 : ((done / total) * 100).round();

    expect(find.text('Progress tugas'), findsOneWidget);
    expect(find.text('$done dari $total tugas selesai'), findsOneWidget);
    expect(find.text('$percent%'), findsOneWidget);
  });

  testWidgets('Task screen supports search without quick add field', (
    WidgetTester tester,
  ) async {
    final AppProvider app = await pumpApp(tester);
    await tester.tap(find.byTooltip('Tugas'));
    await tester.pumpAndSettle();

    // Fitur tambah tugas cepat sudah dihilangkan dari halaman tugas
    expect(find.byTooltip('Tambah tugas cepat'), findsNothing);
    expect(find.text('Tambah tugas cepat...'), findsNothing);

    final TaskItem first = app.tasks.first;
    final TaskItem other = app.tasks.firstWhere(
      (TaskItem task) => !task.title.contains('Praktikum Pemrograman'),
    );
    await tester.enterText(
      find.byType(TextField).first,
      'Praktikum Pemrograman',
    );
    await tester.pumpAndSettle();

    expect(find.text(first.title), findsOneWidget);
    expect(find.text(other.title), findsNothing);
  });

  testWidgets('Task tab opens the manual form with Brain Dump hidden', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Tugas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();

    expect(find.text('Tambah Tugas Baru'), findsOneWidget);
    expect(find.text('JUDUL TUGAS *'), findsOneWidget);
    expect(find.text('AI Brain Dump'), findsNothing);
  });

  testWidgets('Task Brain Dump still works when explicitly enabled', (
    WidgetTester tester,
  ) async {
    await pumpTaskBrainDump(tester, onSave: (_) {});
    await tester.tap(find.text('AI Brain Dump'));
    await tester.pumpAndSettle();

    expect(find.text('AI Brain Dump Tugas'), findsOneWidget);
    expect(find.text('JUDUL TUGAS *'), findsNothing);
    expect(find.text('Tambah Tugas'), findsNothing);

    await tester.tap(find.text('Form Manual'));
    await tester.pumpAndSettle();
    expect(find.text('JUDUL TUGAS *'), findsOneWidget);
    expect(find.text('AI Brain Dump Tugas'), findsNothing);
  });

  testWidgets('Task form keeps the deadline section minimal', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Tugas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();

    expect(find.text('TENGGAT WAKTU *'), findsOneWidget);
    expect(find.byTooltip('Pilih Tanggal'), findsOneWidget);
    expect(find.byTooltip('Pilih Jam'), findsOneWidget);
    // Tugas baru dimulai dari hari ini pukul 23:59, belum terlewat.
    expect(find.text('Hari ini'), findsOneWidget);
    expect(find.text('23:59'), findsOneWidget);
    expect(find.text('Tenggat ini sudah lewat.'), findsNothing);

    // Pintasan dan field teks tenggat yang redundan sudah dihapus.
    expect(find.text('JAM CEPAT'), findsNothing);
    expect(find.text('TANGGAL CEPAT'), findsNothing);
    expect(find.text('Hari ini, 23:59'), findsNothing);
  });

  testWidgets('Task form rejects a deadline that is already in the past', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Tugas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Submit laporan');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();

    // Pilih jam 00:00 hari ini lewat input keyboard pada pemilih jam.
    await tester.ensureVisible(find.byTooltip('Pilih Jam'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pilih Jam'));
    await tester.pumpAndSettle();
    expect(find.text('PILIH JAM TENGGAT'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    final Finder pickerFields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(pickerFields.at(0), '0');
    await tester.enterText(pickerFields.at(1), '0');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('Tenggat ini sudah lewat.'), findsOneWidget);

    await tester.tap(find.text('Tambah Tugas'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Tenggat sudah lewat. Pilih tanggal atau jam yang akan datang.',
      ),
      findsOneWidget,
    );
    expect(find.text('Tambah Tugas Baru'), findsOneWidget);
  });

  testWidgets('Brain dump fills the deadline time from the text', (
    WidgetTester tester,
  ) async {
    await pumpTaskBrainDump(tester, onSave: (_) {});

    await tester.tap(find.text('AI Brain Dump'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'Rapat evaluasi BEM besok jam 7 malam',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Proses Brain Dump ✨'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Proses Brain Dump ✨'));
    await tester.pumpAndSettle();

    expect(find.text('Periksa hasil AI sebelum disimpan'), findsOneWidget);
    expect(find.text('Edit Tugas Ini'), findsOneWidget);

    await tester.tap(find.text('Edit Tugas Ini'));
    await tester.pumpAndSettle();

    expect(find.text('JUDUL TUGAS *'), findsOneWidget);
    expect(find.text('Besok'), findsOneWidget);
    expect(find.text('19:00'), findsOneWidget);
  });

  testWidgets('Brain dump moves a time that already passed to tomorrow', (
    WidgetTester tester,
  ) async {
    await pumpTaskBrainDump(tester, onSave: (_) {});

    await tester.tap(find.text('AI Brain Dump'));
    await tester.pumpAndSettle();

    // Jam 12 malam = 00:00, selalu sudah lewat hari ini, jadi harus besok.
    await tester.enterText(
      find.byType(TextField).first,
      'Ambil laundry jam 12 malam',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Proses Brain Dump ✨'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Proses Brain Dump ✨'));
    await tester.pumpAndSettle();

    expect(find.text('Periksa hasil AI sebelum disimpan'), findsOneWidget);

    await tester.tap(find.text('Edit Tugas Ini'));
    await tester.pumpAndSettle();

    expect(find.text('Besok'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('Tenggat ini sudah lewat.'), findsNothing);
  });

  testWidgets(
    'Task brain dump previews multiple tasks with edit, delete, and save',
    (WidgetTester tester) async {
      final List<TaskItem> saved = <TaskItem>[];
      await pumpTaskBrainDump(tester, onSave: saved.add);
      await tester.tap(find.text('AI Brain Dump'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        'Besok jam 08:00 ada Quiz Kalkulus untuk Tugas Kuliah dan kumpulkan laporan praktikum lalu ambil laundry jam 3 sore',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Proses Brain Dump ✨'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Proses Brain Dump ✨'));
      await tester.pumpAndSettle();

      expect(
        find.text('3 tugas ditemukan. Edit atau hapus dulu sebelum menyimpan.'),
        findsOneWidget,
      );
      expect(find.text('Simpan 3 Tugas'), findsOneWidget);
      expect(find.text('Quiz Kalkulus untuk Tugas Kuliah'), findsOneWidget);
      expect(find.text('Kumpulkan laporan praktikum'), findsOneWidget);
      expect(find.text('Ambil laundry'), findsOneWidget);

      final Finder editSecond = find.text('Edit Tugas Ini').at(1);
      await tester.ensureVisible(editSecond);
      await tester.pumpAndSettle();
      await tester.tap(editSecond);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        'Laporan praktikum final',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Simpan perubahan hasil AI'));
      await tester.pumpAndSettle();

      expect(find.text('Laporan praktikum final'), findsOneWidget);
      expect(
        find.text('3 tugas ditemukan. Edit atau hapus dulu sebelum menyimpan.'),
        findsOneWidget,
      );

      final Finder deleteThird = find.byTooltip('Hapus tugas').last;
      await tester.ensureVisible(deleteThird);
      await tester.pumpAndSettle();
      await tester.tap(deleteThird);
      await tester.pumpAndSettle();

      expect(
        find.text('2 tugas ditemukan. Edit atau hapus dulu sebelum menyimpan.'),
        findsOneWidget,
      );
      expect(find.text('Ambil laundry'), findsNothing);

      final Finder saveButton = find.bySemanticsLabel('Simpan 2 tugas');
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(saved.length, 2);
      expect(
        saved.any(
          (TaskItem task) => task.title == 'Quiz Kalkulus untuk Tugas Kuliah',
        ),
        isTrue,
      );
      expect(
        saved.any((TaskItem task) => task.title == 'Laporan praktikum final'),
        isTrue,
      );
      expect(
        saved.any((TaskItem task) => task.title == 'Ambil laundry'),
        isFalse,
      );
    },
  );

  testWidgets('Edit form keeps the manual layout without mode switcher', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Tugas'));
    await tester.pumpAndSettle();

    final Finder firstTask = find.byTooltip('Buka detail tugas').first;
    await tester.ensureVisible(firstTask);
    await tester.pumpAndSettle();
    await tester.tap(firstTask);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Edit Tugas'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Tugas'), findsOneWidget);
    expect(find.text('JUDUL TUGAS *'), findsOneWidget);
    expect(find.text('Form Manual'), findsNothing);
    expect(find.text('AI Brain Dump'), findsNothing);
  });

  testWidgets('No floating action button remains on any tab', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    for (final String tab in ['Beranda', 'Keuangan', 'Tugas', 'Profil']) {
      await tester.tap(find.byTooltip(tab));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tambah catatan'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
    }
  });

  testWidgets('Horizontal swipe moves between the main tabs', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.fling(find.byType(HomeScreen), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(FinanceScreen), findsOneWidget);

    await tester.fling(find.byType(FinanceScreen), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(TaskScreen), findsOneWidget);

    await tester.fling(find.byType(TaskScreen), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);

    await tester.fling(find.byType(ProfileScreen), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(TaskScreen), findsOneWidget);
  });

  testWidgets('Horizontal swipe does not leave the first or last tab', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    await tester.drag(find.byType(HomeScreen), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ProfileScreen), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('Swipe keeps the scroll position of a tab alive', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    final Finder homeList = find
        .descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(Scrollable),
        )
        .first;

    // Sedikit drift horizontal tidak boleh dianggap sebagai swipe tab.
    await tester.drag(homeList, const Offset(28, -280));
    await tester.pumpAndSettle();
    final double offset = tester
        .state<ScrollableState>(homeList)
        .position
        .pixels;
    expect(offset, greaterThan(0));
    expect(find.byType(FinanceScreen).hitTestable(), findsNothing);

    await tester.fling(find.byType(HomeScreen), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(FinanceScreen), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();

    expect(
      tester.state<ScrollableState>(homeList).position.pixels,
      closeTo(offset, 0.1),
    );
  });

  testWidgets('Deleting a task removes it from the shared task list', (
    WidgetTester tester,
  ) async {
    final AppProvider app = await pumpApp(tester);
    await tester.tap(find.byTooltip('Tugas'));
    await tester.pumpAndSettle();

    final List<TaskItem> pendingTasks =
        app.tasks.where((TaskItem task) => !task.done).toList()
          ..sort((TaskItem a, TaskItem b) {
            if (a.urgent != b.urgent) {
              return a.urgent ? -1 : 1;
            }
            final DateTime? aDate = a.dueDate;
            final DateTime? bDate = b.dueDate;
            if (aDate != null && bDate != null) {
              return aDate.compareTo(bDate);
            }
            if (aDate != null) return -1;
            if (bDate != null) return 1;
            return a.id.compareTo(b.id);
          });
    final TaskItem firstTask = pendingTasks.first;
    final int before = app.tasks.length;

    final Finder firstTaskTile = find.byTooltip('Buka detail tugas').first;
    await tester.ensureVisible(firstTaskTile);
    await tester.pumpAndSettle();
    await tester.tap(firstTaskTile);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Hapus Tugas'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus Tugas?'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
    await tester.pumpAndSettle();

    expect(app.tasks.length, before - 1);
    expect(app.tasks.any((TaskItem task) => task.id == firstTask.id), isFalse);
    expect(find.text(firstTask.title), findsNothing);
  });

  testWidgets('Brain Dump processes finance note into a preview then saves', (
    WidgetTester tester,
  ) async {
    final AppProvider app = await pumpApp(tester);
    final int before = app.transactions.length;

    await tester.tap(find.text('Brain Dump'));
    await tester.pumpAndSettle();

    expect(find.text('AI Brain Dump'), findsOneWidget);
    expect(find.text('AI Brain Dump Pintar'), findsOneWidget);

    await tester.tap(find.text('Belanja sayur 120rb'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Proses Brain Dump'));
    await tester.pumpAndSettle();

    expect(find.text('Periksa hasil AI sebelum disimpan'), findsOneWidget);
    expect(find.text('120000'), findsOneWidget);
    expect(find.text('Simpan Semua Catatan'), findsOneWidget);

    await tester.ensureVisible(find.text('Simpan Semua Catatan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Semua Catatan'));
    await tester.pumpAndSettle();

    expect(app.transactions.length, before + 1);
    expect(app.transactions.first.amount, -120000);
    expect(app.transactions.first.cat, 'belanja');
  });

  testWidgets(
    'Brain Dump handles mixed finance and tasks (finance first then tasks), supports manual edit and AI refinement',
    (WidgetTester tester) async {
      final AppProvider app = await pumpApp(tester);
      final int txBefore = app.transactions.length;
      final int taskBefore = app.tasks.length;

      await tester.tap(find.text('Brain Dump'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.text('Makan batagor 15k lalu besok jam 08:00 quiz kalkulus'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Proses Brain Dump'));
      await tester.pumpAndSettle();

      // Menampilkan bagian Keuangan terlebih dahulu lalu bagian Tugas
      expect(find.text('1. BAGIAN KEUANGAN (1)'), findsOneWidget);
      expect(find.text('2. BAGIAN TUGAS (1)'), findsOneWidget);
      expect(find.text('Edit Manual'), findsNWidgets(2));
      expect(find.text('Perbaiki AI'), findsNWidgets(2));
      expect(find.text('Perbaiki Semua (AI)'), findsOneWidget);

      // Uji perbaikan AI pada 1 item keuangan
      await tester.tap(find.text('Perbaiki AI').first);
      await tester.pumpAndSettle();
      expect(find.text('Minta AI Perbaiki Item Ini'), findsOneWidget);
      await tester.tap(find.text('Ubah nominal jadi 25rb'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perbaiki Item dengan AI'));
      await tester.pumpAndSettle();
      expect(find.text('25000'), findsOneWidget);

      // Simpan semua catatan (keuangan & tugas sekaligus)
      await tester.ensureVisible(find.text('Simpan Semua Catatan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan Semua Catatan'));
      await tester.pumpAndSettle();

      expect(app.transactions.length, txBefore + 1);
      expect(app.transactions.first.amount, -25000);
      expect(app.tasks.length, taskBefore + 1);
      expect(
        app.tasks.any(
          (TaskItem t) => t.title.toLowerCase().contains('quiz kalkulus'),
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'Brain Dump handles incomplete, vague, or rude input by cleaning and inferring intent without rejecting',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ThemeScope(
          controller: ThemeController(),
          child: const MaterialApp(home: BrainDumpFinanceScreen()),
        ),
      );

      // Input tidak sopan + data keuangan tidak lengkap (tanpa nominal) + tugas tidak jelas
      await tester.enterText(
        find.byType(TextField).first,
        'bayar kos sialan lalu tugas kalkulus bangsat',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Proses Brain Dump'));
      await tester.pumpAndSettle();

      // Tidak boleh ditolak, melainkan disimpulkan otomatis (Keuangan dulu, lalu Tugas)
      expect(find.text('Periksa hasil AI sebelum disimpan'), findsOneWidget);
      expect(find.text('1. BAGIAN KEUANGAN (1)'), findsOneWidget);
      expect(find.text('2. BAGIAN TUGAS (1)'), findsOneWidget);
      // Kata kasar sudah dibersihkan dari judul
      expect(find.text('Bayar kos'), findsOneWidget);
      expect(find.text('Tugas kalkulus'), findsOneWidget);
      expect(find.text('Isi nominal'), findsOneWidget);
    },
  );

  testWidgets('Brain Dump separates a completed purchase from planned work', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Brain Dump'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'Tadi beli nasi 15rb; besok bayar listrik 100rb; '
      'revisi bab 2; rapat BEM lusa jam 8 malam; tidak jadi beli kopi 12rb',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Proses Brain Dump'));
    await tester.tap(find.text('Proses Brain Dump'));
    await tester.pumpAndSettle();

    expect(find.text('1. BAGIAN KEUANGAN (1)'), findsOneWidget);
    expect(find.text('2. BAGIAN TUGAS (3)'), findsOneWidget);
    expect(find.text('15000'), findsOneWidget);
    expect(find.textContaining('Bayar listrik'), findsWidgets);
    expect(find.textContaining('Revisi bab 2'), findsWidgets);
    expect(find.textContaining('Beli kopi'), findsNothing);
  });

  testWidgets('Brain Dump saves a past expenses-only list with its dates', (
    WidgetTester tester,
  ) async {
    final AppProvider app = await pumpApp(tester);
    final int tasksBefore = app.tasks.length;
    final int transactionsBefore = app.transactions.length;
    final DateTime now = DateTime.now();
    final String yesterday = DateTime(
      now.year,
      now.month,
      now.day - 1,
    ).toIso8601String().split('T').first;

    await tester.tap(find.text('Brain Dump'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'Pengeluaran kemarin:\n1. Nasi 15rb\n2. Kopi 12k\n3. Sabun 18000\nTotal 45000',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    final Finder process = find.text('Proses Brain Dump');
    await tester.ensureVisible(process);
    await tester.tap(process);
    await tester.pumpAndSettle();

    expect(find.text('1. BAGIAN KEUANGAN (3)'), findsOneWidget);
    final Finder save = find.text('Simpan Semua Catatan');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(app.tasks, hasLength(tasksBefore));
    expect(app.transactions, hasLength(transactionsBefore + 3));
    final Iterable<TransactionItem> saved = app.transactions.take(3);
    expect(
      saved.map((item) => item.amount),
      orderedEquals(<int>[-15000, -12000, -18000]),
    );
    expect(saved.map((item) => item.date), everyElement(yesterday));
  });

  testWidgets('Brain Dump previews a tasks-only list without finance', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Brain Dump'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'Daftar tugas:\n1. Revisi bab 2 besok\n2. Kirim slide lusa\n3. Hubungi dosen\n4. Beli alat tulis 25rb',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    final Finder process = find.text('Proses Brain Dump');
    await tester.ensureVisible(process);
    await tester.tap(process);
    await tester.pumpAndSettle();

    expect(find.text('BAGIAN TUGAS (4)'), findsOneWidget);
    expect(find.textContaining('BAGIAN KEUANGAN'), findsNothing);
  });

  testWidgets('Profile setting rows navigate to five detail screens', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();

    const List<List<String>> routes = [
      ['Notifikasi & Roasting AI', 'Notifikasi & Roasting AI'],
      ['Cadangan Cloud', 'Cadangan Cloud'],
      ['Limit Anggaran', 'Limit Anggaran'],
      ['Simulasi NLP', 'Simulasi NLP'],
      ['Privasi & Keamanan', 'Privasi & Keamanan'],
    ];

    for (final List<String> route in routes) {
      await openProfileSetting(tester, route[0]);
      expect(find.text(route[1]), findsOneWidget);
      expect(find.byTooltip('Kembali'), findsOneWidget);
      await returnFromSetting(tester);
    }
  });

  testWidgets('Notification toggle updates the Profile preview', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await openProfileSetting(tester, 'Notifikasi & Roasting AI');

    expect(find.byType(Switch), findsNWidgets(6));
    final Finder deadlineSwitch = find.descendant(
      of: find.ancestor(
        of: find.text('Deadline Tugas'),
        matching: find.byType(SwitchListTile),
      ),
      matching: find.byType(Switch),
    );
    await tester.tap(deadlineSwitch);
    await tester.pumpAndSettle();
    await returnFromSetting(tester);

    expect(find.text('2 dari 3 kategori aktif'), findsOneWidget);
  });

  testWidgets('Cloud sync shows progress and updates the Profile preview', (
    WidgetTester tester,
  ) async {
    final FakeCloudRepository cloud = FakeCloudRepository();
    addTearDown(cloud.dispose);
    await pumpApp(tester, cloudRepository: cloud);
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await openProfileSetting(tester, 'Cadangan Cloud');

    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.text('Sinkronkan Sekarang'));
    await tester.pump();
    expect(find.text('Menyinkronkan data ke cloud...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(find.text('Baru saja'), findsOneWidget);
    expect(find.text('Cadangan cloud berhasil disinkronkan.'), findsOneWidget);
    expect(cloud.profile?.fullName, ProfileData.initial.fullName);
    await returnFromSetting(tester);
    expect(find.text('Baru saja | Manual'), findsOneWidget);
  });

  testWidgets('Budget limit validates and saves only after confirmation', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await openProfileSetting(tester, 'Limit Anggaran');

    final Finder field = find.byType(TextField);
    await tester.enterText(field, '');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pump();
    expect(find.text('Limit anggaran tidak boleh kosong.'), findsOneWidget);

    await tester.enterText(field, '-5');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pump();
    expect(find.text('Target anggaran tidak boleh negatif.'), findsOneWidget);

    await tester.enterText(field, '2000000');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Rp2.000.000/bulan'), findsOneWidget);
    expect(find.text('Limit anggaran berhasil diperbarui.'), findsOneWidget);

    await openProfileSetting(tester, 'Limit Anggaran');
    await tester.enterText(find.byType(TextField), '3000000');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Rp2.000.000/bulan'), findsOneWidget);
  });

  testWidgets('Saldo dimulai dari nol dan dapat menjadi negatif', (
    WidgetTester tester,
  ) async {
    final AppProvider app = await pumpApp(
      tester,
      transactions: const <TransactionItem>[],
    );
    expect(find.text('Rp0'), findsWidgets);
    expect(app.budgetLimit, 0);
    await app.addTransaction(
      const TransactionItem(
        id: 'expense',
        label: 'Makan',
        amount: -25000,
        cat: 'food',
        time: '09:00',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('-Rp25.000'), findsWidgets);
    expect(find.text('Defisit Rp25.000'), findsOneWidget);

    await app.addTransaction(
      const TransactionItem(
        id: 'income',
        label: 'Tabungan',
        amount: 100000,
        cat: 'other',
        time: '09:30',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rp75.000'), findsOneWidget);
    expect(find.text('Defisit Rp25.000'), findsNothing);

    await tester.tap(find.byTooltip('Keuangan'));
    await tester.pumpAndSettle();
    expect(find.text('Saldo saat ini'), findsOneWidget);
    expect(find.text('Rp75.000'), findsOneWidget);
    expect(find.text('Indikator Anggaran'), findsNothing);
  });

  testWidgets('NLP simulation detects tasks, schedules, and expenses', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await openProfileSetting(tester, 'Simulasi NLP');

    final Finder field = find.byType(TextField);
    await tester.ensureVisible(find.text('Deteksi Kategori'));
    await tester.tap(find.text('Deteksi Kategori'));
    await tester.pump();
    expect(
      find.text('Tuliskan satu kalimat brain-dump terlebih dahulu.'),
      findsOneWidget,
    );

    const List<List<String>> cases = [
      ['Kerjakan tugas laporan', 'Kategori terdeteksi: Tugas'],
      ['Rapat besok jam 10', 'Kategori terdeteksi: Jadwal'],
      ['Beli makan 25000', 'Kategori terdeteksi: Pengeluaran'],
    ];
    for (final List<String> item in cases) {
      await tester.enterText(field, item[0]);
      await tester.ensureVisible(find.text('Deteksi Kategori'));
      await tester.tap(find.text('Deteksi Kategori'));
      await tester.pump();
      expect(find.text(item[1]), findsOneWidget);
    }
  });

  testWidgets('Privacy actions protect destructive and sensitive operations', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();

    await openProfileSetting(tester, 'Privasi & Keamanan');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Buat PIN aplikasi'), findsOneWidget);
    await tester.enterText(textFieldWithLabel('PIN baru'), '12');
    await tester.enterText(textFieldWithLabel('Konfirmasi PIN'), '12');
    await tester.tap(find.widgetWithText(TextButton, 'Simpan PIN'));
    await tester.pump();
    expect(find.text('PIN harus terdiri dari 4-6 digit.'), findsOneWidget);
    await tester.enterText(textFieldWithLabel('PIN baru'), '1234');
    await tester.enterText(textFieldWithLabel('Konfirmasi PIN'), '1234');
    await tester.tap(find.widgetWithText(TextButton, 'Simpan PIN'));
    await tester.pumpAndSettle();
    await returnFromSetting(tester);
    expect(find.text('Biometrik aktif'), findsOneWidget);

    await openProfileSetting(tester, 'Privasi & Keamanan');
    await tester.tap(find.text('Ubah PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Verifikasi PIN'), findsOneWidget);
    await tester.enterText(textFieldWithLabel('PIN saat ini'), '1234');
    await tester.tap(find.widgetWithText(TextButton, 'Lanjut'));
    await tester.pumpAndSettle();
    await tester.enterText(textFieldWithLabel('PIN baru'), '5678');
    await tester.enterText(textFieldWithLabel('Konfirmasi PIN'), '5678');
    await tester.tap(find.widgetWithText(TextButton, 'Simpan PIN'));
    await tester.pumpAndSettle();
    expect(find.text('PIN aplikasi berhasil diperbarui.'), findsOneWidget);

    await tester.ensureVisible(find.text('Ekspor data'));
    await tester.tap(find.text('Ekspor data'));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi Keuangan (CSV)'), findsOneWidget);
    expect(find.text('Semua File Sekaligus (ZIP)'), findsOneWidget);
    await tester.tap(find.text('Simpan ke HP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('File berhasil disimpan'), findsOneWidget);

    await tester.ensureVisible(find.text('Hapus akun'));
    await tester.tap(find.text('Hapus akun'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus akun AturAja?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Batal'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);

    await tester.tap(find.text('Hapus akun'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Hapus Akun'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('Profile edit validates and updates the displayed identity', (
    WidgetTester tester,
  ) async {
    final SettingsController settings = SettingsController();
    addTearDown(settings.dispose);
    await pumpProfile(tester, settings);

    await tester.tap(find.byTooltip('Edit profil'));
    await tester.pumpAndSettle();
    final Finder fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));

    // Pastikan NIM dan Program Studi sudah tidak ada di form Edit Profil
    expect(find.text('NIM'), findsNothing);
    expect(find.text('Program Studi'), findsNothing);
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Email akun tidak dapat diubah.'), findsOneWidget);
    expect(find.text('Password Baru (Opsional)'), findsOneWidget);

    // Email bersifat read-only / tidak dapat diedit
    final TextField emailField = tester.widget<TextField>(fields.at(1));
    expect(emailField.enabled, isFalse);

    await tester.enterText(fields.at(0), '');
    await tester.enterText(fields.at(2), '123');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Username tidak boleh kosong.'), findsOneWidget);
    expect(find.text('Password minimal 6 karakter.'), findsOneWidget);

    await tester.enterText(fields.at(0), 'Budi Santoso');
    await tester.enterText(fields.at(2), 'rahasia123');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Budi Santoso'), findsOneWidget);
    expect(find.text(ProfileData.initial.email), findsOneWidget);
    expect(find.text('BS'), findsOneWidget);
    expect(find.text('Profil berhasil diperbarui.'), findsOneWidget);
  });

  testWidgets('Profile logout requires confirmation and reports session exit', (
    WidgetTester tester,
  ) async {
    final SettingsController settings = SettingsController();
    addTearDown(settings.dispose);
    bool didLogout = false;
    await pumpProfile(
      tester,
      settings,
      onLogout: () async {
        didLogout = true;
      },
    );

    await tester.ensureVisible(find.text('Keluar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari AturAja?'), findsOneWidget);
    expect(find.textContaining('Yakin ingin keluar?'), findsOneWidget);
    expect(didLogout, isFalse);

    await tester.tap(find.widgetWithText(TextButton, 'Keluar'));
    await tester.pumpAndSettle();
    expect(didLogout, isTrue);
  });

  testWidgets('Splash opens login when there is no session', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      initialLocation: '/splash',
      isLoggedIn: false,
      settle: false,
    );

    expect(find.byType(MainShell), findsNothing);
    expect(find.byType(LoginScreen), findsNothing);

    await tester.pump(const Duration(milliseconds: 2900));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
  });

  testWidgets('Login page validates credentials before continuing', (
    WidgetTester tester,
  ) async {
    bool didLogin = false;
    await tester.pumpWidget(
      ThemeScope(
        controller: ThemeController(),
        child: MaterialApp(
          home: LoginScreen(
            onLogin: ({required String email, required String password}) async {
              didLogin = true;
            },
            onGoogleSignIn: () async {},
            onRegister: () {},
          ),
        ),
      ),
    );

    expect(find.text('Masuk ke AturAja'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Masuk'));
    await tester.tap(find.byTooltip('Masuk'));
    await tester.pump();
    expect(find.text('Email tidak boleh kosong.'), findsOneWidget);
    expect(find.text('Kata sandi tidak boleh kosong.'), findsOneWidget);
    expect(didLogin, isFalse);

    final Finder fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'bukan-email');
    await tester.enterText(fields.at(1), '12345');
    await tester.ensureVisible(find.byTooltip('Masuk'));
    await tester.tap(find.byTooltip('Masuk'));
    await tester.pump();
    expect(find.text('Masukkan format email yang valid.'), findsOneWidget);
    expect(find.text('Kata sandi minimal 6 karakter.'), findsOneWidget);
    expect(didLogin, isFalse);

    await tester.enterText(fields.at(0), 'zidan@atmaja.id');
    await tester.enterText(fields.at(1), 'rahasia123');
    tester.testTextInput.hide();
    await tester.ensureVisible(find.byTooltip('Masuk'));
    await tester.tap(find.byTooltip('Masuk'));
    await tester.pumpAndSettle();
    expect(didLogin, isTrue);
  });

  testWidgets('Logout opens login and signing in returns to the app', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Keluar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Keluar'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);

    await tester.ensureVisible(find.byTooltip('Masuk'));
    await tester.tap(find.byTooltip('Masuk'));
    await tester.pump();
    expect(find.text('Email tidak boleh kosong.'), findsOneWidget);

    final Finder fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'zidan@atmaja.id');
    await tester.enterText(fields.at(1), 'rahasia123');
    tester.testTextInput.hide();
    await tester.ensureVisible(find.byTooltip('Masuk'));
    await tester.tap(find.byTooltip('Masuk'));
    await tester.pumpAndSettle();

    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets(
    'Scan struk retries photo, edits and removes line items before saving',
    (WidgetTester tester) async {
      ReceiptCamera.debugCaptureOverride = () async => 'test-receipt.jpg';
      int scanAttempts = 0;
      ReceiptOcrService.debugScanImageOverride = (_) async {
        scanAttempts++;
        return const ReceiptOcrResult(
          merchant: 'Belanja di Indomaret',
          total: 26500,
          date: null,
          items: <ReceiptItem>[
            ReceiptItem(name: 'Susu', amount: 8500),
            ReceiptItem(name: 'Sabun', amount: 15000),
            ReceiptItem(
              name: 'Diskon Member',
              amount: 2000,
              isCharge: true,
              isDiscount: true,
            ),
            ReceiptItem(name: 'Parkir', amount: 5000),
          ],
          rawText: 'INDOMARET\nTOTAL 26500',
        );
      };
      addTearDown(() {
        ReceiptCamera.debugCaptureOverride = null;
        ReceiptOcrService.debugScanImageOverride = null;
      });
      final AppProvider app = await pumpApp(tester);
      final int before = app.transactions.length;

      await tester.tap(find.text('Scan Struk'));
      // ScanScreen runs a perpetual scan-line animation, so pumpAndSettle()
      // would hang forever here; advance frames manually instead.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Ambil Foto Struk'), findsOneWidget);

      await tester.tap(find.byTooltip('Ambil foto'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 950));

      expect(find.text('Pratinjau Struk'), findsOneWidget);
      expect(app.transactions, hasLength(before));
      final Finder retry = find.text('Scan Ulang Foto Ini');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Ulang'));
      await tester.pumpAndSettle();
      expect(scanAttempts, 2);

      // Hapus item terakhir (Parkir)
      final Finder remove = find.byTooltip('Hapus item').last;
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();

      // Nominal diformat dengan RupiahInputFormatter ('8.500')
      final Finder firstAmount = find.widgetWithText(TextField, '8.500');
      await tester.ensureVisible(firstAmount);
      await tester.enterText(firstAmount, '9000');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Konfirmasi & Catat'));
      await tester.tap(find.text('Konfirmasi & Catat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump(const Duration(milliseconds: 400));

      // Diskon 2000 dipotongkan proporsional ke Susu (9000) & Sabun (15000)
      // Total 24000 - 2000 = 22000; default digabung menjadi 1 transaksi di riwayat
      expect(app.transactions.length, before + 1);
      expect(app.transactions[0].label, 'Belanja di Indomaret');
      expect(app.transactions[0].amount, -22000);
      expect(app.transactions[0].cat, 'belanja');
      expect(app.transactions[0].receiptImagePath, isNull);
      expect(find.textContaining('berhasil dicatat'), findsOneWidget);
    },
  );

  testWidgets(
    'Scan struk from gallery loads OCR result via debugPickGalleryOverride',
    (WidgetTester tester) async {
      ReceiptCamera.debugPickGalleryOverride = () async =>
          'gallery-receipt.jpg';
      ReceiptOcrService.debugScanImageOverride = (_) async =>
          const ReceiptOcrResult(
            merchant: 'Alfamart',
            total: 12000,
            date: null,
            items: <ReceiptItem>[
              ReceiptItem(name: 'Air Mineral', amount: 12000),
            ],
            rawText: 'ALFAMART',
          );
      addTearDown(() {
        ReceiptCamera.debugPickGalleryOverride = null;
        ReceiptOcrService.debugScanImageOverride = null;
      });

      final AppProvider app = await pumpApp(tester);
      await tester.tap(find.text('Scan Struk'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('Pilih dari galeri'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 950));

      expect(find.text('Pratinjau Struk'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Alfamart'), findsOneWidget);
      expect(app.transactions, isNotEmpty);
    },
  );

  testWidgets(
    'Scan struk hides receipt-not-detected warning while scanning and shows it only after non-receipt result',
    (WidgetTester tester) async {
      ReceiptCamera.debugCaptureOverride = () async => 'pending-receipt.jpg';
      Completer<ReceiptOcrResult> scanCompleter = Completer<ReceiptOcrResult>();
      ReceiptOcrService.debugScanImageOverride = (_) => scanCompleter.future;
      addTearDown(() {
        ReceiptCamera.debugCaptureOverride = null;
        ReceiptOcrService.debugScanImageOverride = null;
      });

      await pumpApp(tester);
      await tester.tap(find.text('Scan Struk'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.byTooltip('Ambil foto'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Selama scanning masih berlangsung, pemberitahuan gagal TIDAK boleh muncul
      expect(find.text('Pratinjau Struk'), findsOneWidget);
      expect(find.text('Menganalisis struk...'), findsOneWidget);
      expect(
        find.text('Informasi struk tidak terdeteksi — silakan periksa manual'),
        findsNothing,
      );
      expect(
        find.text('Gambar bukan struk atau tidak terbaca'),
        findsNothing,
      );

      // Selesaikan scan dengan skenario BUKAN struk
      scanCompleter.completeError(
        const ReceiptOcrException(
          'Gambar tidak memuat struk belanja, melainkan keyboard dan layar laptop.',
          isGuardrailError: true,
        ),
      );
      await tester.pumpAndSettle();

      // Setelah scan selesai dan hasilnya bukan struk, barulah pemberitahuan muncul
      expect(find.text('Menganalisis struk...'), findsNothing);
      expect(
        find.text('Gambar bukan struk atau tidak terbaca'),
        findsOneWidget,
      );
      expect(
        find.text('Informasi struk tidak terdeteksi — silakan periksa manual'),
        findsOneWidget,
      );

      // Jika scan ulang menghasilkan struk valid, pemberitahuan hilang saat scan & diganti status sukses
      scanCompleter = Completer<ReceiptOcrResult>();
      ReceiptOcrService.debugScanImageOverride = (_) => scanCompleter.future;
      final Finder retry = find.text('Scan Ulang Foto Ini');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pump();

      expect(
        find.text('Informasi struk tidak terdeteksi — silakan periksa manual'),
        findsNothing,
      );

      scanCompleter.complete(
        const ReceiptOcrResult(
          merchant: 'Indomaret',
          total: 15000,
          date: null,
          items: <ReceiptItem>[ReceiptItem(name: 'Roti', amount: 15000)],
          rawText: 'INDOMARET\nTOTAL 15000',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Foto struk berhasil diambil'), findsOneWidget);
      expect(
        find.text('Informasi struk tidak terdeteksi — silakan periksa manual'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Manually adding an expense from Finance updates totals and history',
    (WidgetTester tester) async {
      final AppProvider app = await pumpApp(
        tester,
        initialLocation: '/finance',
        transactions: const <TransactionItem>[],
      );

      await tester.tap(find.bySemanticsLabel('Tambah pengeluaran'));
      await tester.pumpAndSettle();

      expect(find.text('Tambah Pengeluaran'), findsOneWidget);

      final Finder fields = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), '25000');
      expect(find.text('25.000'), findsOneWidget);
      await tester.enterText(fields.at(1), 'Jajan sore');
      await tester.ensureVisible(find.text('Simpan'));
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(app.transactions, hasLength(1));
      expect(app.transactions.first.label, 'Jajan sore');
      expect(app.transactions.first.amount, -25000);
      expect(app.transactions.first.cat, 'food');
      expect(find.textContaining('dicatat'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Jajan sore'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(FinanceScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Jajan sore'), findsOneWidget);
    },
  );

  testWidgets('Finance shows scan expenses in the Belanja category', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      initialLocation: '/finance',
      transactions: const <TransactionItem>[
        TransactionItem(
          id: 'tx-9003',
          label: 'Belanja di Indomaret',
          amount: -28500,
          cat: 'belanja',
          time: '10:00',
        ),
      ],
    );

    await tester.tap(find.text('Per kategori'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Belanja'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Belanja'), findsWidgets);
    expect(find.text('100% dari total pengeluaran'), findsOneWidget);
  });

  testWidgets(
    'Finance screen computes signed balance and category totals from real transactions',
    (WidgetTester tester) async {
      final AppProvider app = await pumpApp(
        tester,
        initialLocation: '/finance',
        transactions: const <TransactionItem>[
          TransactionItem(
            id: 'tx-9001',
            label: 'Makan siang kantin',
            amount: -50000,
            cat: 'food',
            time: '12:00',
          ),
          TransactionItem(
            id: 'tx-9002',
            label: 'Nonton bioskop',
            amount: -50000,
            cat: 'entertainment',
            time: '19:00',
          ),
        ],
      );
      app.settings.setMonthlyBudgetLimit(200000);
      await tester.pumpAndSettle();

      expect(find.text('Saldo saat ini'), findsOneWidget);
      expect(find.text('-Rp100.000'), findsOneWidget);
      expect(find.text('Anggaran Bulan Ini'), findsNothing);

      await tester.tap(find.text('Per kategori'));
      await tester.pumpAndSettle();

      expect(find.text('50% dari total pengeluaran'), findsNWidgets(2));
    },
  );
}
