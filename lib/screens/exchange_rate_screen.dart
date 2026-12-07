import 'package:flutter/material.dart';

import '../services/exchange_rate_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/theme_scope.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Konversi USD ke Rupiah memakai kurs dari REST API (Frankfurter).
class ExchangeRateScreen extends StatefulWidget {
  final ExchangeRateService? service;

  const ExchangeRateScreen({super.key, this.service});

  @override
  State<ExchangeRateScreen> createState() => _ExchangeRateScreenState();
}

class _ExchangeRateScreenState extends State<ExchangeRateScreen> {
  late final ExchangeRateService _service;
  final TextEditingController _amountController = TextEditingController(
    text: '1',
  );
  late Future<double> _rateFuture;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ExchangeRateService();
    _rateFuture = _service.fetchRate();
  }

  @override
  void dispose() {
    _amountController.dispose();
    if (widget.service == null) {
      _service.dispose();
    }
    super.dispose();
  }

  void _reload() => setState(() => _rateFuture = _service.fetchRate());

  @override
  Widget build(BuildContext context) {
    final AppColors c = ThemeScope.of(context).colors;
    return SettingsDetailScaffold(
      title: 'Konversi Kurs',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hitung langganan atau belanja dalam dolar ke Rupiah '
              'menggunakan kurs terbaru.',
              style: AppTypography.body(c.textSub),
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionLabel('Jumlah (USD)'),
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                style: AppTypography.display(c.text),
                decoration: const InputDecoration(
                  labelText: 'Nominal dalam USD',
                  prefixText: '\$ ',
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionLabel('Hasil'),
            FutureBuilder<double>(
              future: _rateFuture,
              builder: (BuildContext context, AsyncSnapshot<double> snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return AppProcessingState(
                    message: 'Mengambil kurs terbaru...',
                    color: c.blue,
                  );
                }
                if (snapshot.hasError) {
                  return _buildError(snapshot.error.toString());
                }
                return _buildResult(c, snapshot.requireData);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(String message) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppErrorMessage(message: message),
        const SizedBox(height: AppSpacing.sm),
        TextButton.icon(
          onPressed: _reload,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Coba lagi'),
        ),
      ],
    );
  }

  Widget _buildResult(AppColors c, double rate) {
    final double amount =
        double.tryParse(_amountController.text.replaceAll(',', '.')) ?? 0;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatRupiah(amount * rate),
            style: AppTypography.display(c.blue),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '1 USD = ${formatRupiah(rate)}',
            style: AppTypography.meta(c.textMuted),
          ),
        ],
      ),
    );
  }
}
