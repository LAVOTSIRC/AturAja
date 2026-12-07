import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/theme_scope.dart';
import '../utils/snackbar_helper.dart';
import '../utils/validators.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/common.dart';

typedef LoginCallback = Future<void> Function({
  required String email,
  required String password,
});

class LoginScreen extends StatefulWidget {
  final LoginCallback onLogin;
  final Future<void> Function() onGoogleSignIn;
  final VoidCallback onRegister;
  final Future<void> Function(String email)? onForgotPassword;

  const LoginScreen({
    super.key,
    required this.onLogin,
    required this.onGoogleSignIn,
    required this.onRegister,
    this.onForgotPassword,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  bool submitting = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  /// Menjalankan [action] dengan status loading dan penanganan error bersama.
  Future<void> _runSubmitting({
    required Future<void> Function() action,
    required String fallbackError,
    String? successMessage,
  }) async {
    if (submitting) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => submitting = true);
    await runAuthAction(
      context,
      action: action,
      fallbackError: fallbackError,
      successMessage: successMessage,
    );
    if (mounted) {
      setState(() => submitting = false);
    }
  }

  Future<void> _submit() async {
    if (submitting || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    await _runSubmitting(
      action: () => widget.onLogin(
        email: emailController.text.trim(),
        password: passwordController.text,
      ),
      fallbackError: 'Gagal masuk. Periksa koneksi lalu coba lagi.',
      successMessage: 'Berhasil masuk. Selamat datang!',
    );
  }

  Future<void> _signInWithGoogle() {
    return _runSubmitting(
      action: widget.onGoogleSignIn,
      fallbackError:
          'Gagal masuk dengan Google. Periksa koneksi lalu coba lagi.',
    );
  }

  Future<void> _openForgotPasswordDialog() async {
    final Future<void> Function(String email)? onForgotPassword =
        widget.onForgotPassword;
    if (onForgotPassword == null || submitting) {
      return;
    }
    FocusScope.of(context).unfocus();
    final String? sentEmail = await showDialog<String>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(
        initialEmail: emailController.text.trim(),
        onSubmit: onForgotPassword,
      ),
    );
    if (!mounted || sentEmail == null) {
      return;
    }
    showSuccessSnackBar(
      context,
      'Link reset kata sandi telah dikirim ke $sentEmail. Cek inbox atau folder spam.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return PopScope(
      canPop: false,
      child: AuthPageScaffold(
        children: [
          const SizedBox(height: AppSpacing.xl),
          const AuthBrand(
            icon: Icons.checklist_rtl_rounded,
            title: 'Masuk ke AturAja',
            subtitle: 'Kelola tugas, keuangan, dan rutinitas harianmu dalam satu tempat.',
          ),
          const SizedBox(height: AppSpacing.xl),
          _buildForm(c),
          const SizedBox(height: AppSpacing.lg),
          _buildAuthHint(c),
          const SizedBox(height: AppSpacing.xs),
          AuthSwitchLink(
            prompt: 'Belum punya akun?',
            action: 'Daftar',
            semanticLabel: 'Buat akun AturAja baru',
            onTap: widget.onRegister,
          ),
        ],
      ),
    );
  }

  Widget _buildForm(AppColors c) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Masuk', style: AppTypography.titleLarge(c.text)),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Gunakan akun yang terdaftar untuk melanjutkan.',
              style: AppTypography.caption(c.textMuted),
            ),
            const SizedBox(height: AppSpacing.lg),
            AuthTextField(
              controller: emailController,
              label: 'Email',
              hint: 'nama@kampus.id',
              icon: Icons.alternate_email_rounded,
              keyboardType: TextInputType.emailAddress,
              autofillHint: AutofillHints.email,
              validator: validateEmail,
            ),
            const SizedBox(height: AppSpacing.md),
            AuthTextField(
              controller: passwordController,
              label: 'Kata sandi',
              hint: 'Minimal 6 karakter',
              icon: Icons.lock_outline_rounded,
              isPassword: true,
              textInputAction: TextInputAction.done,
              autofillHint: AutofillHints.password,
              validator: validatePassword,
              onSubmitted: _submit,
            ),
            if (widget.onForgotPassword != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerRight,
                child: PressableScale(
                  onTap: submitting ? null : _openForgotPasswordDialog,
                  enabled: !submitting,
                  semanticLabel: 'Lupa kata sandi',
                  tooltip: 'Lupa kata sandi',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xxs,
                      vertical: AppSpacing.xs,
                    ),
                    child: Text(
                      'Lupa kata sandi?',
                      style: AppTypography.caption(c.blue)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            PrimaryActionButton(
              label: 'Masuk',
              tooltip: 'Masuk',
              semanticLabel: 'Masuk ke AturAja',
              loading: submitting,
              onTap: _submit,
            ),
            const SizedBox(height: AppSpacing.md),
            _buildDivider(c),
            const SizedBox(height: AppSpacing.md),
            _buildGoogleButton(c),
          ],
        ),
      ),
    );
  }

  Widget _buildDivider(AppColors c) {
    return Row(
      children: [
        Expanded(child: Divider(color: c.border, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Text('atau', style: AppTypography.caption(c.textMuted)),
        ),
        Expanded(child: Divider(color: c.border, thickness: 1)),
      ],
    );
  }

  Widget _buildGoogleButton(AppColors c) {
    return PressableScale(
      onTap: submitting ? null : _signInWithGoogle,
      enabled: !submitting,
      semanticLabel: 'Masuk dengan Google',
      tooltip: 'Masuk dengan Google',
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSpacing.target),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surfaceHigh,
          borderRadius: BorderRadius.circular(AppSpacing.sm),
          border: Border.all(color: c.border, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.g_mobiledata_rounded,
                size: AppSpacing.iconMedium,
                color: c.blue,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  'Masuk dengan Google',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.button(c.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAuthHint(AppColors c) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: c.blueDim,
        borderRadius: BorderRadius.circular(AppSpacing.md),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.shield_outlined,
            size: AppSpacing.iconSmall,
            color: c.blue,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              'Sesi masuk tetap aman dan aktif meskipun aplikasi ditutup dan dibuka kembali.',
              style: AppTypography.caption(c.textSub),
            ),
          ),
        ],
      ),
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;
  final Future<void> Function(String email) onSubmit;

  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.onSubmit,
  });

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _emailController;
  String? _emailError;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) {
      return;
    }
    final String email = _emailController.text.trim();
    final String? error = validateEmail(email);
    if (error != null) {
      setState(() => _emailError = error);
      return;
    }
    setState(() {
      _sending = true;
      _emailError = null;
    });
    try {
      await widget.onSubmit(email);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(email);
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() {
          _sending = false;
          _emailError = failure.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _sending = false;
          _emailError =
              'Gagal mengirim link reset. Periksa koneksi lalu coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text('Reset kata sandi', style: AppTypography.title(c.text)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Masukkan email akunmu. Kami akan mengirim link untuk mengatur ulang kata sandi.',
            style: AppTypography.caption(c.textSub),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_emailError != null) {
                setState(() => _emailError = null);
              }
            },
            onSubmitted: (_) => _submit(),
            style: AppTypography.body(c.text),
            decoration: InputDecoration(
              labelText: 'Email',
              hintText: 'nama@kampus.id',
              errorText: _emailError,
              errorMaxLines: 2,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: _sending ? null : _submit,
          child: _sending
              ? SizedBox(
                  width: AppSpacing.iconSmall,
                  height: AppSpacing.iconSmall,
                  child: CircularProgressIndicator(
                    strokeWidth: AppSpacing.progressThin,
                    color: c.blue,
                  ),
                )
              : const Text('Kirim link'),
        ),
      ],
    );
  }
}
