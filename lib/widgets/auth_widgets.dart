import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/theme_scope.dart';
import '../utils/snackbar_helper.dart';
import 'common.dart';

/// Kerangka halaman autentikasi (login dan register): area aman, scroll, dan
/// konten rata tengah vertikal.
class AuthPageScaffold extends StatelessWidget {
  final List<Widget> children;

  const AuthPageScaffold({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xxl,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      constraints.maxHeight - AppSpacing.md - AppSpacing.xxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Logo, judul, dan subjudul di bagian atas halaman autentikasi.
class AuthBrand extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const AuthBrand({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return Column(
      children: [
        Container(
          width: AppSpacing.huge,
          height: AppSpacing.huge,
          decoration: BoxDecoration(
            color: c.blueDim,
            borderRadius: BorderRadius.circular(AppSpacing.xl),
            border: Border.all(color: c.border),
          ),
          child: Icon(icon, size: AppSpacing.iconLarge, color: c.blue),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          title,
          textAlign: TextAlign.center,
          style: AppTypography.hero(c.text),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: AppTypography.body(c.textSub),
        ),
      ],
    );
  }
}

/// Tombol utama berisi label atau indikator loading.
class PrimaryActionButton extends StatelessWidget {
  final String label;
  final String tooltip;
  final String semanticLabel;
  final bool loading;
  final VoidCallback onTap;

  const PrimaryActionButton({
    super.key,
    required this.label,
    required this.tooltip,
    required this.semanticLabel,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return PressableScale(
      onTap: loading ? null : onTap,
      enabled: !loading,
      semanticLabel: semanticLabel,
      tooltip: tooltip,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSpacing.target),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: loading ? c.surfaceHigh : c.blue,
          borderRadius: BorderRadius.circular(AppSpacing.sm),
          boxShadow: loading
              ? null
              : [
                  BoxShadow(
                    color: c.blue.withValues(alpha: 0.3),
                    blurRadius: AppSpacing.lg,
                    offset: const Offset(0, AppSpacing.xxs),
                  ),
                ],
        ),
        child: loading
            ? SizedBox(
                width: AppSpacing.iconMedium,
                height: AppSpacing.iconMedium,
                child: CircularProgressIndicator(
                  strokeWidth: AppSpacing.progressThin,
                  color: c.onAccent,
                ),
              )
            : Text(label, style: AppTypography.button(c.onAccent)),
      ),
    );
  }
}

/// Field teks dengan ikon, validator, dan (opsional) tombol lihat sandi.
///
/// Dibangun di atas [TextFormField] sehingga divalidasi oleh [Form] induknya.
class AuthTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final String? Function(String?) validator;
  final bool isPassword;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final String autofillHint;
  final VoidCallback? onSubmitted;

  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.validator,
    required this.autofillHint,
    this.isPassword = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
  });

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    final String toggleLabel = _obscure
        ? 'Tampilkan ${widget.label.toLowerCase()}'
        : 'Sembunyikan ${widget.label.toLowerCase()}';
    return TextFormField(
      controller: widget.controller,
      obscureText: widget.isPassword && _obscure,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      autofillHints: [widget.autofillHint],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: widget.validator,
      onFieldSubmitted: widget.onSubmitted == null
          ? null
          : (_) => widget.onSubmitted!(),
      style: AppTypography.body(c.text),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        prefixIcon: Icon(
          widget.icon,
          size: AppSpacing.iconSmall,
          color: c.textMuted,
        ),
        errorMaxLines: 2,
        suffixIcon: widget.isPassword
            ? PressableScale(
                onTap: () => setState(() => _obscure = !_obscure),
                semanticLabel: toggleLabel,
                tooltip: toggleLabel,
                minWidth: AppSpacing.iconBox,
                minHeight: AppSpacing.iconBox,
                child: Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: AppSpacing.iconSmall,
                    color: c.textMuted,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

/// Baris "Belum punya akun? Daftar" atau sebaliknya.
class AuthSwitchLink extends StatelessWidget {
  final String prompt;
  final String action;
  final String semanticLabel;
  final VoidCallback onTap;

  const AuthSwitchLink({
    super.key,
    required this.prompt,
    required this.action,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prompt, style: AppTypography.caption(c.textSub)),
        PressableScale(
          onTap: onTap,
          semanticLabel: semanticLabel,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              action,
              style: AppTypography.caption(c.blue)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

/// Menjalankan aksi autentikasi dan menampilkan snackbar sukses atau gagal.
///
/// [AuthFailure] menampilkan pesannya sendiri; error lain memakai
/// [fallbackError]. Mengembalikan true jika aksi berhasil.
Future<bool> runAuthAction(
  BuildContext context, {
  required Future<void> Function() action,
  required String fallbackError,
  String? successMessage,
}) async {
  try {
    await action();
    if (context.mounted && successMessage != null) {
      showSuccessSnackBar(context, successMessage);
    }
    return true;
  } on AuthFailure catch (error) {
    if (context.mounted) {
      showErrorSnackBar(context, error.message);
    }
  } catch (_) {
    if (context.mounted) {
      showErrorSnackBar(context, fallbackError);
    }
  }
  return false;
}
