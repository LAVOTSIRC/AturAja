import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/id_generator.dart';
import '../data/models.dart';
import '../providers/app_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/theme_scope.dart';
import '../utils/format.dart';
import '../utils/snackbar_helper.dart';
import '../utils/icons.dart';
import '../widgets/common.dart';
import '../widgets/list_controls.dart';
import 'category_detail_screen.dart';

// ── Helpers ──────────────────────────────────────────────────────────────────

String _catLabel(String cat) {
  switch (cat) {
    case 'food':
      return 'Makan & Minum';
    case 'entertainment':
      return 'Hiburan';
    case 'transport':
      return 'Transport';
    case 'belanja':
      return 'Belanja';
    case 'income':
      return 'Pemasukan';
    default:
      return 'Lainnya';
  }
}

String _catKey(String displayName) {
  switch (displayName) {
    case 'Makan & Minum':
      return 'food';
    case 'Hiburan':
      return 'entertainment';
    case 'Transport':
      return 'transport';
    case 'Belanja':
      return 'belanja';
    default:
      return 'other';
  }
}

/// Maximum nominal allowed per transaction, to keep entries realistic.
const int kMaxTransactionAmount = 999999999;

String _monthLabel(DateTime date) {
  const List<String> months = <String>[
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];
  return '${months[date.month - 1]} ${date.year}';
}

// ── Data model ───────────────────────────────────────────────────────────────

class _CategorySlice {
  final String label;
  final int pct;
  final Color color;
  final int amount;
  final String catKey;

  const _CategorySlice(
    this.label,
    this.pct,
    this.color,
    this.amount,
    this.catKey,
  );
}

// ── Screen ───────────────────────────────────────────────────────────────────

class FinanceScreen extends StatefulWidget {
  final VoidCallback onScan;

  const FinanceScreen({super.key, required this.onScan});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

enum _FinanceTypeFilter { all, income, expense }

class _FinanceScreenState extends State<FinanceScreen> {
  static const int _pageSize = 10;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _FinanceTypeFilter _typeFilter = _FinanceTypeFilter.all;
  String _categoryFilter = 'Semua';
  int _visibleCount = _pageSize;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _visibleCount = _pageSize;
    });
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _typeFilter = _FinanceTypeFilter.all;
      _categoryFilter = 'Semua';
      _visibleCount = _pageSize;
    });
  }

  bool get _hasActiveFilter =>
      _searchQuery.trim().isNotEmpty ||
      _typeFilter != _FinanceTypeFilter.all ||
      _categoryFilter != 'Semua';

  List<TransactionItem> _filterTransactions(List<TransactionItem> all) {
    final String query = _searchQuery.trim().toLowerCase();
    return all.where((TransactionItem t) {
      final bool matchesType = switch (_typeFilter) {
        _FinanceTypeFilter.all => true,
        _FinanceTypeFilter.income => t.amount > 0,
        _FinanceTypeFilter.expense => t.amount < 0,
      };
      if (!matchesType) {
        return false;
      }

      if (_categoryFilter != 'Semua') {
        final bool matchesCat = _categoryFilter == 'other'
            ? (t.cat != 'food' &&
                  t.cat != 'entertainment' &&
                  t.cat != 'transport' &&
                  t.cat != 'belanja' &&
                  t.cat != 'income')
            : t.cat == _categoryFilter;
        if (!matchesCat) {
          return false;
        }
      }

      if (query.isEmpty) {
        return true;
      }
      final String label = t.label.toLowerCase();
      final String catLabel = _catLabel(t.cat).toLowerCase();
      final String date = t.date.toLowerCase();
      final String amount = t.amount.abs().toString();
      return label.contains(query) ||
          catLabel.contains(query) ||
          date.contains(query) ||
          amount.contains(query);
    }).toList();
  }

  List<TransactionItem> _transactionsForCategory(
    List<TransactionItem> transactions,
    String catKey,
  ) {
    if (catKey == 'other') {
      return transactions
          .where(
            (t) =>
                t.cat != 'food' &&
                t.cat != 'entertainment' &&
                t.cat != 'transport' &&
                t.cat != 'belanja' &&
                t.cat != 'income',
          )
          .toList();
    }
    return transactions.where((t) => t.cat == catKey).toList();
  }

  void _showAddIncomeModal() => _showAddTransactionModal(isIncome: true);
  void _showAddExpenseModal() => _showAddTransactionModal(isIncome: false);

  void _showAddTransactionModal({required bool isIncome}) {
    final AppColors c = ThemeScope.of(context).colors;
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    const incomeCategories = ['Gaji', 'Kiriman', 'Freelance', 'Lainnya'];
    const expenseCategories = [
      'Makan & Minum',
      'Hiburan',
      'Transport',
      'Belanja',
      'Lainnya',
    ];
    final categories = isIncome ? incomeCategories : expenseCategories;
    String selectedCategory = categories.first;
    String? errorMessage;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppSpacing.lg),
                  ),
                  border: Border.all(color: c.border),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.xxl,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Handle
                      Center(
                        child: Container(
                          width: AppSpacing.sheetHandleWidth,
                          height: AppSpacing.sheetHandleHeight,
                          margin: const EdgeInsets.only(bottom: AppSpacing.md),
                          decoration: BoxDecoration(
                            color: c.surfaceHigh,
                            borderRadius: BorderRadius.circular(
                              AppSpacing.huge,
                            ),
                          ),
                        ),
                      ),
                      // Modal title
                      Row(
                        children: [
                          Container(
                            width: AppSpacing.iconBox,
                            height: AppSpacing.iconBox,
                            decoration: BoxDecoration(
                              color: isIncome ? c.successDim : c.expenseDim,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.sm,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              isIncome
                                  ? Icons.call_received_outlined
                                  : Icons.call_made_outlined,
                              size: AppSpacing.iconSmall,
                              color: isIncome ? c.success : c.expense,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            isIncome
                                ? 'Tambah Pemasukan'
                                : 'Tambah Pengeluaran',
                            style: AppTypography.title(c.text),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Amount field
                      Text('Nominal', style: AppTypography.meta(c.textMuted)),
                      const SizedBox(height: AppSpacing.xs),
                      TextField(
                        controller: amountCtrl,
                        inputFormatters: const [RupiahInputFormatter()],
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        onChanged: (_) {
                          if (errorMessage != null) {
                            setModalState(() => errorMessage = null);
                          }
                        },
                        style: AppTypography.display(c.text),
                        decoration: InputDecoration(
                          hintText: '0',
                          prefixText: 'Rp ',
                          prefixStyle: AppTypography.display(c.textMuted),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Category chips
                      Text('Kategori', style: AppTypography.meta(c.textMuted)),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: categories.map((cat) {
                          final bool active = selectedCategory == cat;
                          return GestureDetector(
                            onTap: () =>
                                setModalState(() => selectedCategory = cat),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: AppSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? (isIncome ? c.successDim : c.expenseDim)
                                    : c.surfaceHigh,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.huge,
                                ),
                                border: Border.all(
                                  color: active
                                      ? (isIncome ? c.success : c.expense)
                                      : c.border,
                                ),
                              ),
                              child: Text(
                                cat,
                                style:
                                    AppTypography.label(
                                      active
                                          ? (isIncome ? c.success : c.expense)
                                          : c.textSub,
                                    ).copyWith(
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Description field
                      Text(
                        'Deskripsi (opsional)',
                        style: AppTypography.meta(c.textMuted),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TextField(
                        controller: descCtrl,
                        maxLength: 60,
                        style: AppTypography.body(c.text),
                        decoration: const InputDecoration(
                          hintText: 'Contoh: Makan siang di warteg',
                        ),
                      ),
                      if (errorMessage != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        AppErrorMessage(message: errorMessage!),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      // Save button
                      SizedBox(
                        width: double.infinity,
                        child: PressableScale(
                          onTap: () {
                            final rawAmount = int.tryParse(
                              amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                            );
                            if (rawAmount == null || rawAmount <= 0) {
                              setModalState(
                                () => errorMessage = 'Nominal wajib diisi dan harus lebih dari Rp0.',
                              );
                              return;
                            }
                            if (rawAmount > kMaxTransactionAmount) {
                              setModalState(
                                () => errorMessage =
                                    'Nominal maksimal ${formatRupiah(kMaxTransactionAmount)}.',
                              );
                              return;
                            }
                            final newId = newDocumentId();
                            final resolvedCatKey = isIncome
                                ? 'income'
                                : _catKey(selectedCategory);
                            final newTransaction = TransactionItem(
                              id: newId,
                              label: descCtrl.text.trim().isEmpty
                                  ? selectedCategory
                                  : descCtrl.text.trim(),
                              amount: isIncome ? rawAmount : -rawAmount,
                              cat: resolvedCatKey,
                              time: TimeOfDay.now().format(ctx),
                              date: 'Hari ini',
                            );
                            HapticFeedback.lightImpact();
                            context.read<AppProvider>().addTransaction(
                              newTransaction,
                            );
                            Navigator.of(ctx).pop();
                            showInfoSnackBar(
                              context,
                              isIncome
                                  ? 'Pemasukan "${newTransaction.label}" dicatat'
                                  : 'Pengeluaran "${newTransaction.label}" dicatat',
                            );
                          },
                          semanticLabel: isIncome
                              ? 'Simpan pemasukan'
                              : 'Simpan pengeluaran',
                          tooltip: 'Simpan',
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: AppSpacing.target,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isIncome ? c.success : c.expense,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.sm,
                              ),
                            ),
                            child: Text(
                              'Simpan',
                              style: AppTypography.button(c.onAccent)
                                  .copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: Text(
                            'Batal',
                            style: AppTypography.label(c.textMuted),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showTransactionDetail(TransactionItem t) {
    final AppProvider app = context.read<AppProvider>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TransactionDetailSheet(
        transaction: t,
        onEdit: (updated) {
          app.updateTransaction(updated);
          showInfoSnackBar(
            context,
            'Perubahan pada "${updated.label}" disimpan',
          );
        },
        onDelete: () {
          final int removedIndex = app.transactions.indexWhere(
            (x) => x.id == t.id,
          );
          app.deleteTransaction(t.id);
          showActionSnackBar(
            context,
            message: '"${t.label}" dihapus dari riwayat',
            actionLabel: 'Urungkan',
            onAction: () {
              app.restoreTransaction(t, index: removedIndex);
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    final AppProvider app = context.watch<AppProvider>();
    final List<TransactionItem> transactions = app.transactions;

    final int totalIncome = transactions
        .where((t) => t.amount > 0)
        .fold(0, (sum, t) => sum + t.amount);
    final int totalExpense = transactions
        .where((t) => t.amount < 0)
        .fold(0, (sum, t) => sum + t.amount.abs());

    // Hitung breakdown pengeluaran per kategori dari transaksi asli, bukan
    // angka statis, supaya selalu sinkron dengan riwayat transaksi.
    final Map<String, int> categoryTotals = {
      'food': 0,
      'entertainment': 0,
      'transport': 0,
      'belanja': 0,
      'other': 0,
    };
    for (final TransactionItem t in transactions) {
      if (t.amount >= 0) continue;
      final String key = switch (t.cat) {
        'food' => 'food',
        'entertainment' => 'entertainment',
        'transport' => 'transport',
        'belanja' => 'belanja',
        _ => 'other',
      };
      categoryTotals[key] = (categoryTotals[key] ?? 0) + t.amount.abs();
    }
    int pctOf(int amount) =>
        totalExpense == 0 ? 0 : ((amount / totalExpense) * 100).round();

    final List<_CategorySlice> cats = [
      _CategorySlice(
        'Makan & Minum',
        pctOf(categoryTotals['food']!),
        c.blue,
        categoryTotals['food']!,
        'food',
      ),
      _CategorySlice(
        'Hiburan',
        pctOf(categoryTotals['entertainment']!),
        c.expense,
        categoryTotals['entertainment']!,
        'entertainment',
      ),
      _CategorySlice(
        'Transport',
        pctOf(categoryTotals['transport']!),
        c.warning,
        categoryTotals['transport']!,
        'transport',
      ),
      _CategorySlice(
        'Belanja',
        pctOf(categoryTotals['belanja']!),
        c.teal,
        categoryTotals['belanja']!,
        'belanja',
      ),
      _CategorySlice(
        'Lainnya',
        pctOf(categoryTotals['other']!),
        c.success,
        categoryTotals['other']!,
        'other',
      ),
    ];

    final List<TransactionItem> filteredTransactions = _filterTransactions(
      transactions,
    );
    final List<TransactionItem> visibleTransactions = filteredTransactions
        .take(_visibleCount)
        .toList();

    return Container(
      color: c.bg,
      child: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Header ────────────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.md,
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
                                'Keuangan',
                                style: AppTypography.titleLarge(c.text),
                              ),
                              const SizedBox(height: AppSpacing.xxs),
                              Text(
                                'Ringkasan ${_monthLabel(DateTime.now())}',
                                style: AppTypography.meta(c.textMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ── Action buttons ────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        // + Pemasukan
                        Expanded(
                          flex: 42,
                          child: _solidActionButton(
                            c,
                            icon: Icons.add_rounded,
                            label: 'Pemasukan',
                            color: c.success,
                            tooltip: 'Tambah pemasukan',
                            onTap: _showAddIncomeModal,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        // – Pengeluaran
                        Expanded(
                          flex: 42,
                          child: _solidActionButton(
                            c,
                            icon: Icons.remove_rounded,
                            label: 'Pengeluaran',
                            color: c.expense,
                            tooltip: 'Tambah pengeluaran',
                            onTap: _showAddExpenseModal,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        // Scan Struk — outline, icon+label stacked, flex 16
                        Expanded(
                          flex: 16,
                          child: PressableScale(
                            onTap: widget.onScan,
                            semanticLabel: 'Scan struk',
                            tooltip: 'Scan struk',
                            child: Container(
                              height: 50,
                              constraints: const BoxConstraints(minWidth: 44),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: c.blueDim,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: c.blue, width: 1.5),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.document_scanner_outlined,
                                    size: 16,
                                    color: c.blue,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Scan',
                                    style: AppTypography.micro(c.blue)
                                        .copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ── Summary cards ─────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _summaryCard(
                            c,
                            Icons.call_received_outlined,
                            'Pemasukan',
                            totalIncome,
                            c.success,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: _summaryCard(
                            c,
                            Icons.call_made_outlined,
                            'Pengeluaran',
                            totalExpense,
                            c.expense,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: AppCard(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Saldo saat ini',
                            style: AppTypography.meta(c.textSub),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            formatRupiahSigned(app.balance),
                            style: AppTypography.title(
                              app.balance < 0 ? c.expense : c.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── Category breakdown ────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('Breakdown Kategori'),
                        Column(
                          children: cats
                              .map(
                                (_CategorySlice slice) => Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.xs,
                                  ),
                                  child: PressableScale(
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => CategoryDetailScreen(
                                            categoryLabel: slice.label,
                                            categoryColor: slice.color,
                                            transactions:
                                                _transactionsForCategory(
                                                  transactions,
                                                  slice.catKey,
                                                ),
                                            onTransactionUpdated:
                                                app.updateTransaction,
                                            onTransactionDeleted:
                                                app.deleteTransaction,
                                            onTransactionRestored:
                                                app.restoreTransaction,
                                          ),
                                        ),
                                      );
                                    },
                                    semanticLabel:
                                        'Lihat detail kategori ${slice.label}',
                                    tooltip: 'Lihat detail ${slice.label}',
                                    child: _categoryCard(c, slice),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),

                  // ── Transaction history header, search, & filters ─────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.xs,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: SectionLabel('Riwayat Transaksi'),
                            ),
                            Text(
                              '${filteredTransactions.length} transaksi',
                              style: AppTypography.micro(c.textMuted),
                            ),
                          ],
                        ),
                        AppSearchField(
                          controller: _searchController,
                          query: _searchQuery,
                          hintText: 'Cari pemasukan atau pengeluaran...',
                          onChanged: (String value) => setState(() {
                            _searchQuery = value;
                            _visibleCount = _pageSize;
                          }),
                          onClear: _clearSearch,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        _buildFilterBar(c, transactions),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Riwayat dibangun lazy & terpaginasi agar daftar panjang tetap rapi.
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              sliver: visibleTransactions.isEmpty
                  ? SliverToBoxAdapter(
                      child: _buildEmptyHistory(transactions.isEmpty),
                    )
                  : SliverList.builder(
                      itemCount: visibleTransactions.length,
                      itemBuilder: (BuildContext context, int index) {
                        final TransactionItem t = visibleTransactions[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: PressableScale(
                            onTap: () => _showTransactionDetail(t),
                            semanticLabel: 'Detail transaksi ${t.label}',
                            tooltip: 'Lihat detail',
                            child: _historyRow(c, t),
                          ),
                        );
                      },
                    ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              sliver: SliverToBoxAdapter(
                child: ListPaginationFooter(
                  visibleCount: visibleTransactions.length,
                  totalCount: filteredTransactions.length,
                  pageSize: _pageSize,
                  unitLabel: 'transaksi',
                  onShowMore: () =>
                      setState(() => _visibleCount += _pageSize),
                  onCollapse: () => setState(() => _visibleCount = _pageSize),
                ),
              ),
            ),
            // Ruang untuk bilah navigasi bawah.
            const SliverToBoxAdapter(
              child: SizedBox(height: AppSpacing.navHeight + AppSpacing.lg),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar(AppColors c, List<TransactionItem> all) {
    final int incomeCount = all.where((TransactionItem t) => t.amount > 0).length;
    final int expenseCount = all.where((TransactionItem t) => t.amount < 0).length;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xs),
      background: c.surface,
      borderColor: c.border.withValues(alpha: 0.55),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: c.surfaceHigh.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(AppSpacing.sm),
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs + 2,
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<_FinanceTypeFilter>(
                    value: _typeFilter,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(AppSpacing.md),
                    dropdownColor: c.surface,
                    icon: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: _typeFilter != _FinanceTypeFilter.all
                          ? c.blue
                          : c.textMuted,
                    ),
                    style: AppTypography.caption(c.text).copyWith(
                      fontWeight: _typeFilter != _FinanceTypeFilter.all
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                    onChanged: (_FinanceTypeFilter? value) {
                      if (value != null) {
                        setState(() {
                          _typeFilter = value;
                          _visibleCount = _pageSize;
                        });
                      }
                    },
                    items: [
                      DropdownMenuItem(
                        value: _FinanceTypeFilter.all,
                        child: Text('Tipe · Semua (${all.length})'),
                      ),
                      DropdownMenuItem(
                        value: _FinanceTypeFilter.income,
                        child: Text('Pemasukan ($incomeCount)'),
                      ),
                      DropdownMenuItem(
                        value: _FinanceTypeFilter.expense,
                        child: Text('Pengeluaran ($expenseCount)'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(width: 1.5, height: 24, color: c.border),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs + 2,
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _categoryFilter,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(AppSpacing.md),
                    dropdownColor: c.surface,
                    icon: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: _categoryFilter != 'Semua' ? c.blue : c.textMuted,
                    ),
                    style: AppTypography.caption(c.text).copyWith(
                      fontWeight: _categoryFilter != 'Semua'
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                    onChanged: (String? value) {
                      if (value != null) {
                        setState(() {
                          _categoryFilter = value;
                          _visibleCount = _pageSize;
                        });
                      }
                    },
                    items: const [
                      DropdownMenuItem(
                        value: 'Semua',
                        child: Text('Kategori · Semua'),
                      ),
                      DropdownMenuItem(
                        value: 'food',
                        child: Text('Makan & Minum'),
                      ),
                      DropdownMenuItem(
                        value: 'entertainment',
                        child: Text('Hiburan'),
                      ),
                      DropdownMenuItem(
                        value: 'transport',
                        child: Text('Transport'),
                      ),
                      DropdownMenuItem(
                        value: 'belanja',
                        child: Text('Belanja'),
                      ),
                      DropdownMenuItem(
                        value: 'income',
                        child: Text('Pemasukan'),
                      ),
                      DropdownMenuItem(
                        value: 'other',
                        child: Text('Lainnya'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_hasActiveFilter) ...[
              Container(width: 1.5, height: 24, color: c.border),
              PressableScale(
                onTap: _resetFilters,
                tooltip: 'Reset filter keuangan',
                semanticLabel: 'Reset filter keuangan',
                minWidth: AppSpacing.targetCompact,
                minHeight: AppSpacing.targetCompact,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                  ),
                  child: Icon(
                    Icons.refresh_rounded,
                    size: AppSpacing.iconSmall,
                    color: c.blue,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyHistory(bool noDataAtAll) {
    if (noDataAtAll) {
      return const AppEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Belum ada transaksi',
        message: 'Riwayat pengeluaran dan pemasukan akan muncul di sini.',
      );
    }
    return AppEmptyState(
      icon: Icons.search_off_rounded,
      title: _searchQuery.trim().isNotEmpty
          ? 'Tidak ada transaksi untuk "$_searchQuery"'
          : 'Tidak ada transaksi sesuai filter',
      message: 'Coba ubah kata kunci atau reset filter untuk melihat riwayat.',
    );
  }

  Widget _solidActionButton(
    AppColors c, {
    required IconData icon,
    required String label,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return PressableScale(
      onTap: onTap,
      semanticLabel: tooltip,
      tooltip: tooltip,
      child: Container(
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppSpacing.iconSmall, color: c.onAccent),
            const SizedBox(width: AppSpacing.xxs),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.label(
                  c.onAccent,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(
    AppColors c,
    IconData icon,
    String label,
    int value,
    Color color,
  ) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AppSpacing.iconSmall, color: color),
          const SizedBox(height: AppSpacing.xs),
          Text(label, style: AppTypography.micro(c.textMuted)),
          const SizedBox(height: AppSpacing.xxs),
          Text(formatRupiah(value), style: AppTypography.title(color)),
        ],
      ),
    );
  }

  Widget _categoryCard(AppColors c, _CategorySlice slice) {
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        slice.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.label(c.text),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      formatRupiah(slice.amount),
                      style: AppTypography.label(slice.color)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.huge),
                  child: LinearProgressIndicator(
                    value: slice.pct / 100,
                    minHeight: AppSpacing.progressThin,
                    backgroundColor: c.surfaceHigh,
                    valueColor: AlwaysStoppedAnimation<Color>(slice.color),
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  '${slice.pct}% dari total pengeluaran',
                  style: AppTypography.micro(c.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Icon(
            Icons.chevron_right,
            size: AppSpacing.iconSmall,
            color: c.textMuted,
          ),
        ],
      ),
    );
  }

  Widget _historyRow(AppColors c, TransactionItem t) {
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
                Text(
                  '${t.time} · ${_catLabel(t.cat)}',
                  style: AppTypography.caption(c.textMuted),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Text(
                '${isExpense ? '-' : '+'}${formatRupiah(t.amount.abs())}',
                style: AppTypography.label(isExpense ? c.expense : c.success)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Icon(
                Icons.chevron_right,
                size: AppSpacing.sm,
                color: c.textMuted,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Transaction detail bottom sheet ──────────────────────────────────────────

class _TransactionDetailSheet extends StatefulWidget {
  final TransactionItem transaction;
  final void Function(TransactionItem updated) onEdit;
  final VoidCallback onDelete;

  const _TransactionDetailSheet({
    required this.transaction,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState extends State<_TransactionDetailSheet> {
  late TextEditingController _labelCtrl;
  late TextEditingController _amountCtrl;
  late String _selectedCategory;
  String? _errorMessage;

  static const _expenseCats = [
    'Makan & Minum',
    'Hiburan',
    'Transport',
    'Belanja',
    'Lainnya',
  ];
  static const _incomeCats = ['Gaji', 'Kiriman', 'Freelance', 'Lainnya'];

  @override
  void initState() {
    super.initState();
    _labelCtrl = TextEditingController(text: widget.transaction.label);
    _amountCtrl = TextEditingController(
      text: formatRupiah(widget.transaction.amount).substring(2),
    );
    _selectedCategory = _catLabel(widget.transaction.cat);
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _save(AppColors c) {
    if (_labelCtrl.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Deskripsi wajib diisi.');
      return;
    }
    final rawAmount = int.tryParse(
      _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
    );
    if (rawAmount == null || rawAmount <= 0) {
      setState(() => _errorMessage = 'Nominal harus lebih dari Rp0.');
      return;
    }
    if (rawAmount > kMaxTransactionAmount) {
      setState(
        () => _errorMessage =
            'Nominal maksimal ${formatRupiah(kMaxTransactionAmount)}.',
      );
      return;
    }
    final isExpense = widget.transaction.amount < 0;
    final resolvedCat = isExpense
        ? _catKey(_selectedCategory)
        : (widget.transaction.cat == 'income'
              ? 'income'
              : _catKey(_selectedCategory));
    final updated = widget.transaction.copyWith(
      label: _labelCtrl.text.trim(),
      amount: isExpense ? -rawAmount : rawAmount,
      cat: resolvedCat,
    );
    HapticFeedback.lightImpact();
    widget.onEdit(updated);
    Navigator.of(context).pop();
  }

  Future<void> _confirmDelete(AppColors c) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.md),
          side: BorderSide(color: c.border),
        ),
        title: Text('Hapus transaksi?', style: AppTypography.title(c.text)),
        content: Text(
          'Transaksi "${widget.transaction.label}" akan dihapus dari riwayat.',
          style: AppTypography.body(c.textSub),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text('Batal', style: AppTypography.label(c.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              'Hapus',
              style: AppTypography.label(c.expense)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop();
      widget.onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    final bool isExpense = widget.transaction.amount < 0;
    final List<String> cats = isExpense ? _expenseCats : _incomeCats;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.lg),
        ),
        border: Border.all(color: c.border),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xxl,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
          0,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: AppSpacing.sheetHandleWidth,
                height: AppSpacing.sheetHandleHeight,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: c.surfaceHigh,
                  borderRadius: BorderRadius.circular(AppSpacing.huge),
                ),
              ),
            ),

            // Header — icon + label + amount
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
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
                    transactionIcon(widget.transaction),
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
                        widget.transaction.label,
                        style: AppTypography.title(c.text),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${widget.transaction.date} · ${widget.transaction.time}',
                        style: AppTypography.meta(c.textMuted),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${isExpense ? '-' : '+'}${formatRupiah(widget.transaction.amount.abs())}',
                  style: AppTypography.display(
                    isExpense ? c.expense : c.success,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Badges row
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: c.surfaceHigh,
                    borderRadius: BorderRadius.circular(AppSpacing.huge),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.label_outline,
                        size: AppSpacing.sm,
                        color: c.textSub,
                      ),
                      const SizedBox(width: AppSpacing.xxs),
                      Text(
                        _catLabel(widget.transaction.cat),
                        style: AppTypography.meta(c.textSub),
                      ),
                    ],
                  ),
                ),
                if (widget.transaction.consumtive) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: c.warningDim,
                      borderRadius: BorderRadius.circular(AppSpacing.huge),
                      border: Border.all(color: c.warning),
                    ),
                    child: Text(
                      'konsumtif',
                      style: AppTypography.micro(c.warning),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Editable fields ──────────────────────────────────────
            Text('Edit Deskripsi', style: AppTypography.overline(c.textMuted)),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _labelCtrl,
              maxLength: 60,
              onChanged: (_) {
                if (_errorMessage != null) {
                  setState(() => _errorMessage = null);
                }
              },
              style: AppTypography.body(c.text),
              decoration: const InputDecoration(labelText: 'Deskripsi'),
            ),
            Text('Nominal', style: AppTypography.overline(c.textMuted)),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _amountCtrl,
              inputFormatters: const [RupiahInputFormatter()],
              keyboardType: TextInputType.number,
              onChanged: (_) {
                if (_errorMessage != null) {
                  setState(() => _errorMessage = null);
                }
              },
              style: AppTypography.body(c.text),
              decoration: InputDecoration(
                labelText: 'Nominal',
                prefixText: 'Rp ',
                prefixStyle: AppTypography.body(c.textMuted),
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: AppSpacing.xs),
              AppErrorMessage(message: _errorMessage!),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text('Kategori', style: AppTypography.overline(c.textMuted)),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: cats.map((cat) {
                final bool active = _selectedCategory == cat;
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? (isExpense ? c.expenseDim : c.successDim)
                          : c.surfaceHigh,
                      borderRadius: BorderRadius.circular(AppSpacing.huge),
                      border: Border.all(
                        color: active
                            ? (isExpense ? c.expense : c.success)
                            : c.border,
                      ),
                    ),
                    child: Text(
                      cat,
                      style:
                          AppTypography.label(
                            active
                                ? (isExpense ? c.expense : c.success)
                                : c.textSub,
                          ).copyWith(
                            fontWeight: active
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Receipt section ──────────────────────────────────────
            Text('Foto Struk', style: AppTypography.overline(c.textMuted)),
            const SizedBox(height: AppSpacing.xs),
            if (widget.transaction.receiptImagePath != null &&
                File(widget.transaction.receiptImagePath!).existsSync())
              GestureDetector(
                onTap: () => _showFullscreenPhoto(
                  context,
                  widget.transaction.receiptImagePath!,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.md),
                  child: Stack(
                    children: [
                      Image.file(
                        File(widget.transaction.receiptImagePath!),
                        width: double.infinity,
                        height: 150,
                        fit: BoxFit.cover,
                      ),
                      Positioned(
                        right: AppSpacing.xs,
                        bottom: AppSpacing.xs,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(AppSpacing.xs),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.zoom_in_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Perbesar',
                                style: AppTypography.micro(Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                height: 120,
                decoration: BoxDecoration(
                  color: c.surfaceHigh,
                  borderRadius: BorderRadius.circular(AppSpacing.md),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: AppSpacing.iconLarge,
                      color: c.textMuted,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      widget.transaction.receiptImagePath != null
                          ? 'Foto struk tidak ditemukan di perangkat'
                          : 'Tidak ada foto struk',
                      style: AppTypography.caption(c.textMuted),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.lg),

            // ── Action buttons ───────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: PressableScale(
                    onTap: () => _save(c),
                    semanticLabel: 'Simpan perubahan',
                    tooltip: 'Simpan',
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.target,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.blue,
                        borderRadius: BorderRadius.circular(AppSpacing.sm),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_rounded,
                            size: AppSpacing.iconSmall,
                            color: c.onAccent,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            'Simpan',
                            style: AppTypography.button(c.onAccent),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: PressableScale(
                    onTap: () => _confirmDelete(c),
                    semanticLabel: 'Hapus transaksi',
                    tooltip: 'Hapus',
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.target,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.expenseDim,
                        borderRadius: BorderRadius.circular(AppSpacing.sm),
                        border: Border.all(color: c.expense),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: AppSpacing.iconSmall,
                            color: c.expense,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text('Hapus', style: AppTypography.button(c.expense)),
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
    );
  }

  void _showFullscreenPhoto(BuildContext context, String imagePath) {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(AppSpacing.md),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Center(
                child: Image.file(File(imagePath), fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: AppSpacing.xs,
              right: AppSpacing.xs,
              child: IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                tooltip: 'Tutup',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
