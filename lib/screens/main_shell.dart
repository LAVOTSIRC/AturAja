import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/theme_scope.dart';
import '../utils/responsive.dart';
import '../widgets/common.dart';

class MainShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  const MainShell({
    super.key,
    required this.navigationShell,
    required this.children,
  });

  void _onTabTapped(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    final int tab = navigationShell.currentIndex;

    return Scaffold(
      backgroundColor: c.shell,
      body: _SwipeableBranchView(
        navigationShell: navigationShell,
        children: children,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: c.navBg,
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: Responsive.navHeight(context),
            child: Row(
              children: <Widget>[
                _navItem(c, tab, 0, Icons.home_outlined, 'Beranda'),
                _navItem(
                  c,
                  tab,
                  1,
                  Icons.account_balance_wallet_outlined,
                  'Keuangan',
                ),
                _navItem(c, tab, 2, Icons.task_alt_outlined, 'Tugas'),
                _navItem(c, tab, 3, Icons.person_outline, 'Profil'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(
    AppColors c,
    int activeIndex,
    int index,
    IconData icon,
    String label,
  ) {
    final bool active = activeIndex == index;
    return Expanded(
      child: PressableScale(
        onTap: () => _onTabTapped(index),
        selected: active,
        semanticLabel: label,
        tooltip: label,
        excludeSemantics: true,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: AppSpacing.navHeight),
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          decoration: BoxDecoration(
            color: active ? c.blueDim : c.transparent,
            borderRadius: BorderRadius.circular(AppSpacing.huge),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: AppSpacing.iconMedium,
                color: active ? c.blue : c.textMuted,
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                label,
                style: AppTypography.micro(active ? c.blue : c.textMuted)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Menampilkan seluruh branch Navigator dalam satu [PageView] agar perpindahan
/// tab bisa diikuti jari secara langsung (interaktif), bukan loncat setelah
/// gesture selesai. Halaman yang tidak aktif tetap disimpan agar state dan
/// posisi scroll tidak hilang.
class _SwipeableBranchView extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  const _SwipeableBranchView({
    required this.navigationShell,
    required this.children,
  });

  @override
  State<_SwipeableBranchView> createState() => _SwipeableBranchViewState();
}

class _SwipeableBranchViewState extends State<_SwipeableBranchView> {
  late final PageController _pageController;
  late int _currentPage;
  int _animationToken = 0;
  int? _programmaticTarget;

  double _dragStartPixels = 0;
  int _dragStartPage = 0;
  double _dragDelta = 0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.navigationShell.currentIndex;
    _pageController = PageController(initialPage: _currentPage);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final AppProvider? app = context.read<AppProvider?>();
      if (app != null) {
        unawaited(app.requestInitialPermissionsIfNeeded());
      }
    });
  }

  @override
  void didUpdateWidget(covariant _SwipeableBranchView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final int target = widget.navigationShell.currentIndex;
    if (target != _currentPage) {
      _currentPage = target;
      _animateToPage(target);
    }
  }

  Future<void> _animateToPage(int target) async {
    final int token = ++_animationToken;
    if (!_pageController.hasClients) {
      _programmaticTarget = null;
      return;
    }

    _programmaticTarget = target;
    try {
      await _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } finally {
      if (mounted && token == _animationToken) {
        _programmaticTarget = null;
        final double? page = _pageController.page;
        if (page != null) {
          final int settledPage = page.round();
          if (settledPage != _currentPage) {
            _currentPage = settledPage;
            widget.navigationShell.goBranch(settledPage);
          }
        }
      }
    }
  }

  void _onDragStart(DragStartDetails details) {
    final ScrollPosition position = _pageController.position;
    _animationToken++;
    _programmaticTarget = null;
    _isDragging = true;
    position.jumpTo(position.pixels);

    _dragStartPixels = position.pixels;
    _dragStartPage = (_pageController.page ?? _currentPage.toDouble()).round();
    _dragDelta = 0;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_isDragging) {
      return;
    }

    _dragDelta += details.delta.dx;
    final ScrollPosition position = _pageController.position;
    final double next = (_dragStartPixels - _dragDelta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    position.jumpTo(next);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging) {
      return;
    }

    _isDragging = false;
    final ScrollPosition position = _pageController.position;
    final double viewport = position.viewportDimension;
    final double velocity = details.primaryVelocity ?? 0;
    final bool goNext = _dragDelta < -viewport * 0.18 || velocity < -350;
    final bool goPrevious = _dragDelta > viewport * 0.18 || velocity > 350;

    int target = _dragStartPage;
    if (goNext) {
      target++;
    } else if (goPrevious) {
      target--;
    }
    _settleTo(target);
  }

  void _onDragCancel() {
    if (!_isDragging) {
      return;
    }
    _isDragging = false;
    _settleTo(_dragStartPage);
  }

  void _settleTo(int target) {
    final int next = target.clamp(0, widget.children.length - 1);
    _currentPage = next;
    if (widget.navigationShell.currentIndex != next) {
      widget.navigationShell.goBranch(next);
    }
    _animateToPage(next);
  }

  void _onPageChanged(int index) {
    // During a manual drag the route is only updated after the finger is
    // released. This prevents a half-way page from hijacking vertical scrolls.
    if (_isDragging) {
      return;
    }
    if (_programmaticTarget != null) {
      if (index == _programmaticTarget) {
        _programmaticTarget = null;
      }
      return;
    }
    if (index == _currentPage) {
      return;
    }

    _currentPage = index;
    widget.navigationShell.goBranch(index);
  }

  @override
  void dispose() {
    _animationToken++;
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        _DeliberateHorizontalDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<
              _DeliberateHorizontalDragGestureRecognizer
            >(
              () =>
                  _DeliberateHorizontalDragGestureRecognizer(debugOwner: this),
              (_DeliberateHorizontalDragGestureRecognizer instance) {
                instance
                  ..onStart = _onDragStart
                  ..onUpdate = _onDragUpdate
                  ..onEnd = _onDragEnd
                  ..onCancel = _onDragCancel;
              },
            ),
      },
      child: PageView(
        controller: _pageController,
        // Gesture halaman ditangani sendiri agar butuh gerakan horizontal
        // yang lebih disengaja. Scroll vertikal di dalam halaman tetap bebas.
        physics: const NeverScrollableScrollPhysics(),
        allowImplicitScrolling: true,
        onPageChanged: _onPageChanged,
        children: <Widget>[
          for (int index = 0; index < widget.children.length; index++)
            _BranchPage(
              key: ValueKey<int>(index),
              active: index == widget.navigationShell.currentIndex,
              child: widget.children[index],
            ),
        ],
      ),
    );
  }
}

/// Recognizer horizontal dengan ambang lebih tinggi daripada scroll vertikal.
/// Jadi gerakan vertikal (dengan sedikit drift ke samping) tetap menjadi scroll,
/// sedangkan swipe ke samping yang disengaja baru memindahkan halaman.
class _DeliberateHorizontalDragGestureRecognizer
    extends HorizontalDragGestureRecognizer {
  _DeliberateHorizontalDragGestureRecognizer({super.debugOwner});

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    final double slop =
        deviceTouchSlop ?? computeHitSlop(pointerDeviceKind, gestureSettings);
    return globalDistanceMoved.abs() > slop * 2.25;
  }
}

class _BranchPage extends StatefulWidget {
  final Widget child;
  final bool active;

  const _BranchPage({super.key, required this.child, required this.active});

  @override
  State<_BranchPage> createState() => _BranchPageState();
}

class _BranchPageState extends State<_BranchPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TickerMode(enabled: widget.active, child: widget.child);
  }
}
