import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'config/routes.dart';
import 'data/firestore_repository.dart';
import 'providers/app_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/settings_provider.dart';
import 'services/app_lock_service.dart';
import 'services/auth_service.dart';
import 'services/budget_alert_service.dart';
import 'services/data_export_service.dart';
import 'services/local_notification_service.dart';
import 'services/roasting_ai_service.dart';
import 'theme/app_colors.dart';
import 'theme/app_spacing.dart';
import 'theme/app_typography.dart';
import 'theme/theme_scope.dart';
import 'widgets/app_lock_gate.dart';

/// Aktifkan App Check (`--dart-define=ENABLE_APP_CHECK=true`) hanya saat build
/// didistribusikan melalui Google Play Store / App Store. Untuk distribusi APK
/// langsung (mis. GitHub Releases), Play Integrity menolak APK non-Play Store
/// di sisi klien sehingga memutus panggilan AI meskipun App Check Unenforced.
const bool _kEnableAppCheck = bool.fromEnvironment('ENABLE_APP_CHECK');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  if (_kEnableAppCheck) {
    try {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
        providerApple: kDebugMode
            ? const AppleDebugProvider()
            : const AppleAppAttestProvider(),
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('App Check gagal diaktifkan: $error');
      }
    }
  }
  final AuthProvider auth = AuthProvider(service: FirebaseAuthService());
  await auth.initialize();
  final LocalNotificationService notificationService =
      LocalNotificationService();
  await notificationService.initialize();
  final BudgetAlertService budgetAlertService = BudgetAlertService(
    notifications: notificationService,
  );
  final RoastingAiService roastingAiService = RoastingAiService();
  final AppProvider app = await AppProvider.loadPersistent(
    userId: auth.user?.uid,
    userEmail: auth.user?.email,
    cloudRepository: FirestoreCloudRepository(),
    notifications: notificationService,
    budgetAlerts: budgetAlertService,
    roastingGenerator: roastingAiService,
  );
  auth.addListener(() {
    unawaited(app.switchUser(auth.user?.uid, userEmail: auth.user?.email));
  });
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppProvider>.value(value: app),
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ThemeController>.value(value: app.theme),
        ChangeNotifierProvider<SettingsController>.value(value: app.settings),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  final String initialLocation;
  final AppLockService? appLockService;
  final DataExportService? exportService;

  const MyApp({
    super.key,
    this.initialLocation = AppRoutes.splash,
    this.appLockService,
    this.exportService,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  late final AuthProvider _auth;
  late final AppProvider _app;
  late final GoRouter _router;
  late final AppLockService _appLockService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _auth = context.read<AuthProvider>();
    _app = context.read<AppProvider>();
    _appLockService = widget.appLockService ?? AppLockService();
    _router = createAppRouter(
      initialLocation: widget.initialLocation,
      auth: _auth,
      appLockService: _appLockService,
      exportService: widget.exportService,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      unawaited(_app.onAppForeground());
    } else {
      _app.onAppBackgrounded();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  ThemeData _theme(AppColors c, Brightness brightness) {
    final ColorScheme scheme =
        ColorScheme.fromSeed(
          seedColor: c.blue,
          brightness: brightness,
        ).copyWith(
          primary: c.blue,
          onPrimary: c.onAccent,
          secondary: c.success,
          onSecondary: c.onAccent,
          error: c.expense,
          onError: c.onAccent,
          surface: c.surface,
          onSurface: c.onSurface,
        );
    final TextTheme textTheme = AppTypography.apply(
      ThemeData(brightness: brightness).textTheme,
      c.text,
    );
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSpacing.sm),
      borderSide: BorderSide(color: c.border, width: 1.5),
    );
    final OutlineInputBorder focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSpacing.sm),
      borderSide: BorderSide(color: c.focus, width: 1.5),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AppTypography.fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.bg,
      textTheme: textTheme,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        hintStyle: AppTypography.body(c.textMuted),
        labelStyle: AppTypography.body(c.textSub),
        border: border,
        enabledBorder: border,
        focusedBorder: focusedBorder,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.blue,
          minimumSize: const Size(AppSpacing.target, AppSpacing.target),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.surfaceHigh,
        contentTextStyle: AppTypography.body(c.text),
        actionTextColor: c.blue,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeController theme = context.watch<ThemeController>();
    final AppColors c = theme.colors;
    final Brightness brightness = theme.isDark
        ? Brightness.dark
        : Brightness.light;

    return ThemeScope(
      controller: theme,
      child: MaterialApp.router(
        title: 'AturAja',
        debugShowCheckedModeBanner: false,
        theme: _theme(c, brightness),
        routerConfig: _router,
        builder: (BuildContext context, Widget? child) {
          final SettingsController settings = context
              .watch<SettingsController>();
          return AppLockGate(
            settings: settings,
            service: _appLockService,
            child: child ?? const SizedBox.shrink(),
          );
        },
      ),
    );
  }
}
