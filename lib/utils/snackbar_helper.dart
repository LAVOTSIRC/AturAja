import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// Durasi singkat untuk snackbar informasi tanpa aksi.
const Duration kInfoSnackBarDuration = Duration(milliseconds: 1600);

/// Durasi lebih panjang untuk snackbar dengan tombol aksi (mis. Urungkan).
const Duration kActionSnackBarDuration = Duration(seconds: 4);

/// Membungkus konten snackbar agar selain bisa di-swipe ke bawah (bawaan
/// [DismissDirection.down]), juga langsung tertutup saat di-swipe ke samping.
class _HorizontalSwipeDismiss extends StatefulWidget {
  final Widget child;
  final VoidCallback onDismissed;

  const _HorizontalSwipeDismiss({
    required this.child,
    required this.onDismissed,
  });

  @override
  State<_HorizontalSwipeDismiss> createState() =>
      _HorizontalSwipeDismissState();
}

class _HorizontalSwipeDismissState extends State<_HorizontalSwipeDismiss> {
  double _dragDistance = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dragDistance = 0,
      onHorizontalDragUpdate: (DragUpdateDetails details) {
        _dragDistance += details.primaryDelta ?? 0;
      },
      onHorizontalDragEnd: (DragEndDetails details) {
        final double velocity = details.primaryVelocity?.abs() ?? 0;
        if (_dragDistance.abs() >= 24 || velocity >= 200) {
          widget.onDismissed();
        }
        _dragDistance = 0;
      },
      child: widget.child,
    );
  }
}

/// Menampilkan snackbar teks polos untuk informasi singkat (cepat hilang).
void showInfoSnackBar(
  BuildContext context,
  String message, {
  Duration duration = kInfoSnackBarDuration,
}) {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) {
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: duration,
        dismissDirection: DismissDirection.down,
        content: _HorizontalSwipeDismiss(
          onDismissed: () =>
              messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.swipe),
          child: Text(message),
        ),
      ),
    );
}

/// Menampilkan snackbar dengan tombol aksi (mis. "Urungkan" atau "Pengaturan")
/// yang dapat disingkirkan dengan swipe ke samping maupun ke bawah.
void showActionSnackBar(
  BuildContext context, {
  required String message,
  required String actionLabel,
  required VoidCallback onAction,
  Duration duration = kActionSnackBarDuration,
}) {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) {
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: duration,
        dismissDirection: DismissDirection.down,
        content: _HorizontalSwipeDismiss(
          onDismissed: () =>
              messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.swipe),
          child: Text(message),
        ),
        action: SnackBarAction(label: actionLabel, onPressed: onAction),
      ),
    );
}

void showSuccessSnackBar(BuildContext context, String message) {
  _showStatusSnackBar(
    context,
    message: message,
    icon: Icons.check_circle_outline_rounded,
    iconColor: Theme.of(context).colorScheme.secondary,
  );
}

void showErrorSnackBar(BuildContext context, String message) {
  _showStatusSnackBar(
    context,
    message: message,
    icon: Icons.error_outline_rounded,
    iconColor: Theme.of(context).colorScheme.error,
  );
}

void _showStatusSnackBar(
  BuildContext context, {
  required String message,
  required IconData icon,
  required Color iconColor,
}) {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) {
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: kInfoSnackBarDuration,
        dismissDirection: DismissDirection.down,
        content: _HorizontalSwipeDismiss(
          onDismissed: () =>
              messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.swipe),
          child: Row(
            children: <Widget>[
              Icon(icon, size: AppSpacing.iconSmall, color: iconColor),
              const SizedBox(width: AppSpacing.xs),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
}
