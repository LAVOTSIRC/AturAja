import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/theme_scope.dart';
import 'common.dart';

/// Kolom pencarian seragam untuk daftar Tugas dan Keuangan.
class AppSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const AppSearchField({
    super.key,
    required this.controller,
    required this.query,
    required this.hintText,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      background: c.surface,
      borderColor: c.border.withValues(alpha: 0.55),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            color: c.textMuted,
            size: AppSpacing.iconSmall,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: AppTypography.body(c.text),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: AppTypography.body(c.textMuted),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.xs,
                ),
                isDense: true,
              ),
            ),
          ),
          if (query.isNotEmpty)
            PressableScale(
              onTap: onClear,
              tooltip: 'Hapus pencarian',
              semanticLabel: 'Hapus pencarian',
              minWidth: AppSpacing.targetCompact,
              minHeight: AppSpacing.targetCompact,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxs),
                child: Icon(
                  Icons.close_rounded,
                  color: c.textMuted,
                  size: AppSpacing.iconSmall,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kontrol paginasi di bawah daftar panjang agar 100+ item tidak langsung
/// memenuhi layar sekaligus.
class ListPaginationFooter extends StatelessWidget {
  final int visibleCount;
  final int totalCount;
  final int pageSize;
  final String unitLabel;
  final VoidCallback onShowMore;
  final VoidCallback onCollapse;

  const ListPaginationFooter({
    super.key,
    required this.visibleCount,
    required this.totalCount,
    required this.pageSize,
    required this.unitLabel,
    required this.onShowMore,
    required this.onCollapse,
  });

  @override
  Widget build(BuildContext context) {
    if (totalCount <= pageSize) {
      return const SizedBox.shrink();
    }
    final AppColors c = ThemeScope.of(context).colors;
    final int shown = visibleCount.clamp(0, totalCount);
    final int remaining = totalCount - shown;
    final bool canCollapse = shown > pageSize;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: AppSpacing.sm),
      child: AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        background: c.surface,
        borderColor: c.border.withValues(alpha: 0.55),
        child: Column(
          children: [
            Text(
              'Menampilkan $shown dari $totalCount $unitLabel',
              style: AppTypography.micro(c.textMuted),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (remaining > 0)
                  Expanded(
                    child: PressableScale(
                      onTap: onShowMore,
                      semanticLabel:
                          'Tampilkan lebih banyak $unitLabel ($remaining tersisa)',
                      tooltip: 'Tampilkan lebih banyak',
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: AppSpacing.targetCompact,
                        ),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: c.blueDim,
                          borderRadius: BorderRadius.circular(AppSpacing.sm),
                          border: Border.all(
                            color: c.blue.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.expand_more_rounded,
                              size: AppSpacing.iconSmall,
                              color: c.blue,
                            ),
                            const SizedBox(width: AppSpacing.xxs),
                            Text(
                              'Tampilkan lebih banyak ($remaining tersisa)',
                              style: AppTypography.caption(
                                c.blue,
                              ).copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (remaining > 0 && canCollapse)
                  const SizedBox(width: AppSpacing.xs),
                if (canCollapse)
                  PressableScale(
                    onTap: onCollapse,
                    semanticLabel: 'Ringkas daftar $unitLabel',
                    tooltip: 'Ringkas daftar',
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: AppSpacing.targetCompact,
                      ),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceHigh,
                        borderRadius: BorderRadius.circular(AppSpacing.sm),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.expand_less_rounded,
                            size: AppSpacing.iconSmall,
                            color: c.textSub,
                          ),
                          const SizedBox(width: AppSpacing.xxs),
                          Text(
                            'Ringkas',
                            style: AppTypography.caption(
                              c.textSub,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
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
}

/// Membungkus kartu daftar agar dapat digeser ke kiri untuk membuka tombol
/// tempat sampah tanpa langsung menghapus item. Penghapusan hanya dipicu saat
/// pengguna menekan tombol sampah.
class SwipeRevealDeleteTile extends StatefulWidget {
  final Widget child;
  final VoidCallback onDelete;
  final String deleteTooltip;
  final String deleteSemanticLabel;

  const SwipeRevealDeleteTile({
    super.key,
    required this.child,
    required this.onDelete,
    this.deleteTooltip = 'Hapus tugas',
    this.deleteSemanticLabel = 'Hapus tugas',
  });

  @override
  State<SwipeRevealDeleteTile> createState() => _SwipeRevealDeleteTileState();
}

class _SwipeRevealDeleteTileState extends State<SwipeRevealDeleteTile>
    with SingleTickerProviderStateMixin {
  static const double _actionWidth = 80;

  late final AnimationController _controller;

  bool get _isOpen => _controller.value > 0.05;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close() => _controller.animateTo(0, curve: Curves.easeOutCubic);

  void _open() => _controller.animateTo(1, curve: Curves.easeOutCubic);

  void _handleDragUpdate(DragUpdateDetails details) {
    final double delta = details.primaryDelta ?? 0;
    final double next = (_controller.value - (delta / _actionWidth)).clamp(
      0.0,
      1.0,
    );
    _controller.value = next;
  }

  void _handleDragEnd(DragEndDetails details) {
    final double velocity = details.primaryVelocity ?? 0;
    if (velocity < -220 || _controller.value >= 0.4) {
      _open();
    } else {
      _close();
    }
  }

  void _handleDeletePressed() {
    _close();
    widget.onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpacing.md),
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              alignment: Alignment.centerRight,
              color: c.expense,
              child: SizedBox(
                width: _actionWidth,
                height: double.infinity,
                child: PressableScale(
                  onTap: _handleDeletePressed,
                  tooltip: widget.deleteTooltip,
                  semanticLabel: widget.deleteSemanticLabel,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.delete_outline_rounded,
                        color: c.onAccent,
                        size: AppSpacing.iconMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Hapus',
                        style: AppTypography.micro(
                          c.onAccent,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, Widget? child) {
              return Transform.translate(
                offset: Offset(-_controller.value * _actionWidth, 0),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: _handleDragUpdate,
                  onHorizontalDragEnd: _handleDragEnd,
                  onTap: _isOpen ? _close : null,
                  child: AbsorbPointer(absorbing: _isOpen, child: child),
                ),
              );
            },
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
