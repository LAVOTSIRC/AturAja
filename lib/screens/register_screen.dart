import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/theme_scope.dart';
import '../utils/validators.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/common.dart';

typedef RegisterCallback = Future<void> Function({
  required String email,
  required String password,
});

class RegisterScreen extends StatefulWidget {
  final RegisterCallback onRegister;
  final VoidCallback onLogin;

  const RegisterScreen({
    super.key,
    required this.onRegister,
    required this.onLogin,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmationController = TextEditingController();
  bool submitting = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    confirmationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (submitting || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => submitting = true);
    await runAuthAction(
      context,
      action: () => widget.onRegister(
        email: emailController.text.trim(),
        password: passwordController.text,
      ),
      fallbackError: 'Gagal membuat akun. Periksa koneksi lalu coba lagi.',
      successMessage: 'Akun berhasil dibuat. Cek email kamu untuk verifikasi.',
    );
    if (mounted) {
      setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return AuthPageScaffold(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: PressableScale(
            onTap: widget.onLogin,
            semanticLabel: 'Kembali ke halaman masuk',
            tooltip: 'Kembali',
            child: Icon(
              Icons.arrow_back_rounded,
              color: c.text,
              size: AppSpacing.iconMedium,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const AuthBrand(
          icon: Icons.person_add_alt_1_rounded,
          title: 'Buat akun AturAja',
          subtitle: 'Satu akun untuk mengatur tugas dan keuanganmu.',
        ),
        const SizedBox(height: AppSpacing.xl),
        _buildForm(c),
        const SizedBox(height: AppSpacing.lg),
        AuthSwitchLink(
          prompt: 'Sudah punya akun?',
          action: 'Masuk',
          semanticLabel: 'Masuk ke akun yang sudah ada',
          onTap: widget.onLogin,
        ),
      ],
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
            Text('Daftar', style: AppTypography.titleLarge(c.text)),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Gunakan email aktif dan kata sandi yang aman.',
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
              autofillHint: AutofillHints.newPassword,
              validator: validatePassword,
            ),
            const SizedBox(height: AppSpacing.md),
            AuthTextField(
              controller: confirmationController,
              label: 'Konfirmasi kata sandi',
              hint: 'Ulangi kata sandi',
              icon: Icons.lock_reset_rounded,
              isPassword: true,
              textInputAction: TextInputAction.done,
              autofillHint: AutofillHints.newPassword,
              validator: (String? value) =>
                  validatePasswordConfirmation(value, passwordController.text),
              onSubmitted: _submit,
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryActionButton(
              label: 'Daftar',
              tooltip: 'Daftar',
              semanticLabel: 'Daftar akun AturAja',
              loading: submitting,
              onTap: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
