import 'dart:async';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../utils/snackbar_helper.dart';
import '../data/models.dart';
import '../data/roasting_intensity.dart';
import '../data/roasting_notification.dart';
import '../providers/app_provider.dart';
import '../services/roasting_ai_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/theme_scope.dart';
import '../utils/format.dart';
import '../utils/icons.dart';
import '../utils/responsive.dart';
import '../widgets/common.dart';
import '../widgets/roasting_toast.dart';

String greetingForHour(int hour) {
  if (hour >= 5 && hour < 12) {
    return 'Selamat pagi';
  }
  if (hour >= 12 && hour < 15) {
    return 'Selamat siang';
  }
  if (hour >= 15 && hour < 18) {
    return 'Selamat sore';
  }
  return 'Selamat malam';
}

/// Roasting cadangan ketika Gemini gagal, tetap mengikuti intensitas pilihan.
String fallbackRoastFor({
  required RoastingIntensity intensity,
  required int pendingTasks,
  required int totalExpense,
  required int budgetLimit,
  String? userName,
}) {
  final String name = resolveGreetingName(userName);
  final bool hasPendingTasks = pendingTasks > 0;
  final bool overBudget = budgetLimit > 0 && totalExpense > budgetLimit;

  switch (intensity) {
    case RoastingIntensity.santai:
      if (hasPendingTasks && overBudget) {
        return 'Tugasmu masih ada yang menunggu dan pengeluaran sudah melewati '
            'anggaran. Tidak apa-apa, mulai dari satu langkah kecil: pilih '
            'satu tugas lalu tahan dulu pengeluaran yang belum mendesak.';
      }
      if (hasPendingTasks) {
        return 'Masih ada $pendingTasks tugas yang menunggu, tetapi kamu sudah '
            'punya waktu untuk memulai. Pilih satu tugas paling ringan hari '
            'ini dan beri dirimu apresiasi setelah menyelesaikannya.';
      }
      if (overBudget) {
        return 'Pengeluaranmu sudah melewati anggaran, jadi waktunya lebih '
            'berhati-hati. Cek lagi kebutuhan yang benar-benar penting dan '
            'sisihkan sedikit untuk tabungan.';
      }
      return 'Agenda hari ini sudah beres, kerja bagus! '
          'Pertahankan ritme ini dan tetap sempatkan istirahat agar besok '
          'tetap bersemangat.';

    case RoastingIntensity.seimbang:
      if (hasPendingTasks && overBudget) {
        return '$name, tugas masih menumpuk dan pengeluaran sudah lewat '
            'anggaran. Pilih satu tugas sekarang, lalu tahan checkout '
            'berikutnya supaya dompet dan deadline sama-sama tidak menangis.';
      }
      if (hasPendingTasks) {
        return '$name, $pendingTasks tugas masih menunggu sementara kamu sibuk '
            'mencari waktu yang sempurna. Mulai satu tugas sekarang, karena '
            'to-do list tidak bisa dicentang sendiri.';
      }
      if (overBudget) {
        return '$name, anggaranmu sudah mulai menipis. Dompetmu sudah memberi '
            'peringatan; jangan sampai saldo tinggal kenangan sebelum akhir '
            'bulan.';
      }
      return '$name, tidak ada tugas yang menunggu. Jangan terlena; '
          'pertahankan kebiasaan ini sebelum deadline dan dompet kembali '
          'bikin panik.';

    case RoastingIntensity.pedas:
      if (hasPendingTasks && overBudget) {
        return '$name, tugas menumpuk dan anggaran sudah lewat, tapi sepertinya '
            'kamu masih sibuk mencari alasan. Tutup tab belanja, buka satu '
            'tugas, dan buktikan kamu bisa berhenti menunda.';
      }
      if (hasPendingTasks) {
        return '$name, $pendingTasks tugas masih menunggu, tapi kamu lebih rajin '
            'membuka to-do list daripada mengerjakannya. Pilih satu, kerjakan '
            'sekarang, dan jangan biarkan deadline yang mengambil alih '
            'kendali.';
      }
      if (overBudget) {
        return 'Anggaranmu hampir habis, $name. Sepertinya tombol checkout lebih '
            'sering kamu kunjungi daripada halaman pengaturan keuangan. '
            'Saatnya berhenti dan benahi prioritasmu.';
      }
      return '$name, daftar tugasmu kosong, jangan sampai kenyamanan ini '
          'jadi alasan untuk bersantai berlebihan. Pertahankan disiplinmu '
          'sebelum dompet dan deadline bersekongkol.';
  }
}

class HomeScreen extends StatefulWidget {
  final VoidCallback onScan;
  final VoidCallback onAddTask;
  final VoidCallback onBrainDump;
  final VoidCallback? onViewFinance;
  final VoidCallback? onViewTasks;
  final RoastingAiGenerator? roastingAiGenerator;

  const HomeScreen({
    super.key,
    required this.onScan,
    required this.onAddTask,
    required this.onBrainDump,
    this.onViewFinance,
    this.onViewTasks,
    this.roastingAiGenerator,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool showRoast = false;
  bool isRoastLoading = false;
  String? roastMessage;
  RoastingAiGenerator? _roastingAiService;
  late final Timer _greetingTimer;

  @override
  void initState() {
    super.initState();
    _greetingTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _greetingTimer.cancel();
    super.dispose();
  }

  void _showMessage(String message) {
    showInfoSnackBar(context, message);
  }

  Future<void> _showRoasting(AppProvider app) async {
    if (!app.settings.roastingAiEnabled || isRoastLoading) {
      return;
    }
    setState(() {
      isRoastLoading = true;
      showRoast = true;
    });
    try {
      final RoastingAiGenerator service = _roastingAiService ??=
          widget.roastingAiGenerator ?? RoastingAiService();
      roastMessage = await service.generate(
        totalExpense: app.totalExpense,
        pendingTasks: app.pendingTaskCount,
        transactionCount: app.transactions.length,
        intensity: app.settings.roastingIntensity,
        userName: app.profile.fullName,
      );
    } on FirebaseAIException {
      roastMessage = _fallbackRoast(app);
    } on TimeoutException {
      roastMessage = _fallbackRoast(app);
    } on FormatException {
      roastMessage = _fallbackRoast(app);
    }
    if (mounted) {
      setState(() => isRoastLoading = false);
    }
  }

  String _fallbackRoast(AppProvider app) {
    return fallbackRoastFor(
      intensity: app.settings.roastingIntensity,
      pendingTasks: app.pendingTaskCount,
      totalExpense: app.monthlyExpense,
      budgetLimit: app.budgetLimit,
      userName: app.profile.fullName,
    );
  }

  List<_QuickActionData> get quickActions => [
    _QuickActionData(
      Icons.add_task_outlined,
      'Tambah Tugas',
      widget.onAddTask,
      isEmphasized: true,
    ),
    _QuickActionData(Icons.camera_alt_outlined, 'Scan Struk', widget.onScan),
    _QuickActionData(
      Icons.psychology_outlined,
      'Brain Dump',
      widget.onBrainDump,
    ),
  ];

  List<TaskItem> _upcomingDeadlineTasks(List<TaskItem> allTasks) {
    final List<TaskItem> pending = allTasks
        .where((TaskItem task) => !task.done)
        .toList();
    pending.sort((TaskItem a, TaskItem b) {
      if (a.dueDate != null && b.dueDate != null) {
        return a.dueDate!.compareTo(b.dueDate!);
      }
      if (a.dueDate != null) return -1;
      if (b.dueDate != null) return 1;
      if (a.urgent != b.urgent) return a.urgent ? -1 : 1;
      return a.title.compareTo(b.title);
    });
    return pending;
  }

  @override
  Widget build(BuildContext context) {
    final AppProvider app = context.watch<AppProvider>();
    final AppColors c = ThemeScope.of(context).colors;
    final int spent = app.monthlyExpense;
    final int balance = app.balance;
    final List<TaskItem> allPendingTasks = _upcomingDeadlineTasks(app.tasks);
    final List<TaskItem> nearDeadlineTasks = allPendingTasks.take(3).toList();
    final int hiddenTaskCount =
        allPendingTasks.length - nearDeadlineTasks.length;
    final List<TransactionItem> recent = app.recentTransactions
        .take(3)
        .toList();
    final int hiddenRecentCount = app.transactions.length - recent.length;
    final EdgeInsets pagePadding = Responsive.pagePadding(context);
    final List<TaskItem> urgentTasks = app.urgentTasks;

    return Container(
      color: c.bg,
      child: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: AppSpacing.screenBottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      pagePadding.left,
                      AppSpacing.lg,
                      pagePadding.right,
                      AppSpacing.xs,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                greetingForHour(DateTime.now().hour),
                                style: AppTypography.caption(c.textMuted),
                              ),
                              const SizedBox(height: AppSpacing.xxs),
                              Text(
                                app.profile.fullName,
                                style: AppTypography.title(c.text),
                              ),
                            ],
                          ),
                        ),
                        CircleIconButton(
                          icon: Icons.notifications_none,
                          tooltip: 'Notifikasi',
                          semanticLabel: 'Buka notifikasi',
                          showDot: true,
                          onTap: () => unawaited(_showRoasting(app)),
                        ),
                      ],
                    ),
                  ),
                  if (showRoast && app.settings.roastingAiEnabled)
                    RoastingToast(
                      message: isRoastLoading
                          ? 'Roasting sedang dipanaskan...'
                          : (roastMessage ?? _fallbackRoast(app)),
                      onClose: () => setState(() => showRoast = false),
                    ),
                  Container(
                    margin: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs,
                      AppSpacing.md,
                      0,
                    ),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          c.surface,
                          Color.alphaBlend(
                            c.blue.withValues(alpha: 0.10),
                            c.surface,
                          ),
                        ],
                      ),
                      border: Border.all(color: c.border),
                      borderRadius: BorderRadius.circular(AppSpacing.lg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Saldo saat ini',
                          style: AppTypography.meta(c.textSub),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: Text(
                            formatRupiahSigned(balance),
                            style: AppTypography.hero(
                              balance < 0 ? c.expense : c.text,
                            ),
                          ),
                        ),
                        if (balance < 0) ...[
                          Text(
                            'Defisit ${formatRupiah(balance)}',
                            style: AppTypography.caption(c.expense),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        Text(
                          'Pengeluaran bulan ini · ${formatRupiah(spent)}',
                          style: AppTypography.meta(c.textSub),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('Aksi Cepat'),
                        Row(
                          children: [
                            for (int i = 0; i < quickActions.length; i++) ...[
                              if (i > 0) const SizedBox(width: AppSpacing.xs),
                              _quickAction(c, quickActions[i]),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (urgentTasks.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.md,
                        0,
                      ),
                      child: GestureDetector(
                        onTap: widget.onViewTasks,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: c.urgentBg,
                            borderRadius: BorderRadius.circular(AppSpacing.md),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.report_problem_outlined,
                                size: AppSpacing.iconSmall,
                                color: c.onAlert,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Tenggat dalam 24 jam',
                                      style: AppTypography.caption(
                                        c.onAlert,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: AppSpacing.xxs),
                                    Text(
                                      '${urgentTasks.take(2).map((TaskItem task) => task.title).join(' • ')}'
                                      '${urgentTasks.length > 2 ? ' (+${urgentTasks.length - 2} lainnya)' : ''}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.meta(c.onAlert)
                                          .copyWith(
                                            color: c.onAlert.withValues(
                                              alpha: 0.9,
                                            ),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                size: AppSpacing.iconSmall,
                                color: c.onAlert,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: SectionLabel('Tugas Dekat Deadline'),
                            ),
                            SizedBox(
                              height: AppSpacing.target,
                              child: TextButton(
                                onPressed:
                                    widget.onViewTasks ??
                                    () => _showMessage(
                                      'Daftar tugas tersedia di tab Tugas.',
                                    ),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(
                                    AppSpacing.target,
                                    AppSpacing.target,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.xs,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Lihat semua',
                                      style: AppTypography.caption(
                                        c.blue,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(width: AppSpacing.xxs),
                                    Icon(
                                      Icons.chevron_right,
                                      size: AppSpacing.iconSmall,
                                      color: c.blue,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (nearDeadlineTasks.isEmpty)
                          const AppEmptyState(
                            icon: Icons.task_alt_outlined,
                            title: 'Belum ada tugas aktif',
                            message:
                                'Semua tugasmu selesai atau belum ada tenggat terdekat.',
                          )
                        else
                          Column(
                            children: [
                              ...nearDeadlineTasks.map(
                                (TaskItem task) => Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.xs,
                                  ),
                                  child: _HomeTaskRow(task: task),
                                ),
                              ),
                              if (hiddenTaskCount > 0)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: AppSpacing.xxs,
                                  ),
                                  child: PressableScale(
                                    onTap: widget.onViewTasks,
                                    semanticLabel:
                                        'Lihat $hiddenTaskCount tugas lainnya di Tugas',
                                    tooltip: 'Lihat semua tugas',
                                    child: AppCard(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.md,
                                        vertical: AppSpacing.sm,
                                      ),
                                      background: c.surface,
                                      borderColor: c.border.withValues(
                                        alpha: 0.55,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              '+$hiddenTaskCount tugas lainnya · Lihat semua',
                                              overflow: TextOverflow.ellipsis,
                                              maxLines: 1,
                                              style: AppTypography.caption(
                                                c.blue,
                                              ).copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.xxs),
                                          Icon(
                                            Icons.arrow_forward_rounded,
                                            size: AppSpacing.iconSmall,
                                            color: c.blue,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: SectionLabel('Transaksi Terbaru'),
                            ),
                            SizedBox(
                              height: AppSpacing.target,
                              child: TextButton(
                                onPressed:
                                    widget.onViewFinance ??
                                    () => _showMessage(
                                      'Riwayat lengkap akan segera tersedia.',
                                    ),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(
                                    AppSpacing.target,
                                    AppSpacing.target,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.xs,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Lihat semua',
                                      style: AppTypography.caption(
                                        c.blue,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(width: AppSpacing.xxs),
                                    Icon(
                                      Icons.chevron_right,
                                      size: AppSpacing.iconSmall,
                                      color: c.blue,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (recent.isEmpty)
                          const AppEmptyState(
                            icon: Icons.receipt_long_outlined,
                            title: 'Belum ada transaksi',
                            message:
                                'Catat pengeluaran atau pemasukan pertamamu hari ini.',
                          )
                        else
                          Column(
                            children: [
                              ...recent.map(
                                (TransactionItem t) => Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.xs,
                                  ),
                                  child: _TransactionRow(t: t),
                                ),
                              ),
                              if (hiddenRecentCount > 0)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: AppSpacing.xxs,
                                  ),
                                  child: PressableScale(
                                    onTap: widget.onViewFinance,
                                    semanticLabel:
                                        'Lihat $hiddenRecentCount transaksi lainnya di Keuangan',
                                    tooltip: 'Lihat semua transaksi',
                                    child: AppCard(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.md,
                                        vertical: AppSpacing.sm,
                                      ),
                                      background: c.surface,
                                      borderColor: c.border.withValues(
                                        alpha: 0.55,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              '+$hiddenRecentCount transaksi lainnya · Lihat semua',
                                              overflow: TextOverflow.ellipsis,
                                              maxLines: 1,
                                              style: AppTypography.caption(
                                                c.blue,
                                              ).copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.xxs),
                                          Icon(
                                            Icons.arrow_forward_rounded,
                                            size: AppSpacing.iconSmall,
                                            color: c.blue,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickAction(AppColors c, _QuickActionData action) {
    return Expanded(
      child: PressableScale(
        onTap: action.onTap,
        semanticLabel: action.label,
        tooltip: action.label,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.quickActionHeight,
          ),
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm,
            horizontal: AppSpacing.xxs,
          ),
          decoration: BoxDecoration(
            color: action.emphasized ? c.blue : c.surface,
            border: Border.all(color: action.emphasized ? c.blue : c.border),
            borderRadius: BorderRadius.circular(AppSpacing.sm),
            boxShadow: [
              BoxShadow(
                color: action.emphasized
                    ? c.blue.withValues(alpha: 0.24)
                    : c.blue.withValues(alpha: 0.08),
                blurRadius: AppSpacing.sm,
                spreadRadius: -4,
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                action.icon,
                size: AppSpacing.iconSmall,
                color: action.emphasized ? c.onAccent : c.blue,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                action.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.label(
                  action.emphasized ? c.onAccent : c.textSub,
                ).copyWith(height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionData {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool? _emphasized;

  bool get emphasized => _emphasized ?? false;

  const _QuickActionData(
    this.icon,
    this.label,
    this.onTap, {
    bool? isEmphasized,
  }) : _emphasized = isEmphasized;
}

class _HomeTaskRow extends StatelessWidget {
  final TaskItem task;

  const _HomeTaskRow({required this.task});

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    final bool isUrgent =
        task.urgent ||
        (task.dueDate != null &&
            task.dueDate!.isBefore(
              DateTime.now().add(const Duration(hours: 24)),
            ));
    final Color accent = isUrgent ? c.expense : c.blue;
    final Color accentDim = isUrgent ? c.expenseDim : c.surfaceHigh;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          Container(
            width: AppSpacing.iconBox,
            height: AppSpacing.iconBox,
            decoration: BoxDecoration(
              color: accentDim,
              borderRadius: BorderRadius.circular(AppSpacing.sm),
            ),
            alignment: Alignment.center,
            child: Icon(
              isUrgent
                  ? Icons.schedule_rounded
                  : Icons.event_note_outlined,
              size: AppSpacing.iconSmall,
              color: accent,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label(c.text),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      task.sub,
                      style: AppTypography.caption(c.textMuted),
                    ),
                    if (task.isOverdue)
                      Pill(
                        text: 'terlambat',
                        color: c.expense,
                        background: c.expenseDim,
                      )
                    else if (isUrgent)
                      Pill(
                        text: 'mendesak',
                        color: c.expense,
                        background: c.expenseDim,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            task.deadlineLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption(
              isUrgent ? c.expense : c.textSub,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  final TransactionItem t;

  const _TransactionRow({required this.t});

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    final bool isExpense = t.amount < 0;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          Container(
            width: AppSpacing.iconBox,
            height: AppSpacing.iconBox,
            decoration: BoxDecoration(
              color: isExpense ? c.expenseDim : c.successDim,
              borderRadius: BorderRadius.circular(AppSpacing.sm),
            ),
            alignment: Alignment.center,
            child: Icon(
              transactionIcon(t),
              size: AppSpacing.iconSmall,
              color: isExpense ? c.expense : c.success,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label(c.text),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(t.time, style: AppTypography.caption(c.textMuted)),
                    if (t.consumtive)
                      Pill(
                        text: 'konsumtif',
                        color: c.warning,
                        background: c.warningDim,
                      ),
                  ],
                ),
              ],
            ),
          ),
          Row(
            children: [
              Icon(
                isExpense ? Icons.arrow_downward : Icons.arrow_upward,
                size: AppSpacing.sm,
                color: isExpense ? c.expense : c.success,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                '${isExpense ? '-' : '+'}${formatRupiah(t.amount)}',
                style: AppTypography.label(isExpense ? c.expense : c.success)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
