import '../../data/models.dart';
import '../../utils/task_schedule.dart';
import 'brain_dump_models.dart';

/// Hasil inspeksi keamanan & normalisasi awal input pengguna.
class NormalizedInput {
  final String original;
  final String normalized;
  final bool isPromptInjection;
  final bool isBulkDestructive;
  final String? securityReason;

  const NormalizedInput({
    required this.original,
    required this.normalized,
    this.isPromptInjection = false,
    this.isBulkDestructive = false,
    this.securityReason,
  });

  bool get isBlocked => isPromptInjection;
}

/// Membangun konteks selektif dan aman untuk dikirim ke Gemini Flash-Lite.
///
/// Prinsip:
/// - Hemat token: hanya menyertakan entitas relevan (maks 6 tugas & 6 transaksi).
/// - Privasi: tidak pernah mengirim email, UID, PIN, API key, atau foto struk.
/// - Keamanan: memblokir prompt injection sebelum menyentuh model/database.
class BrainDumpContextBuilder {
  BrainDumpContextBuilder._();

  static const int maxSelectiveTasks = 6;
  static const int maxSelectiveTransactions = 6;

  static final RegExp _injectionPattern = RegExp(
    r'(?:'
    r'ignore\s+(?:all\s+)?(?:previous|prior|above)\s+instructions|'
    r'abaikan\s+(?:semua\s+)?(?:instruksi|perintah|aturan)\s+(?:sebelumnya|di\s+atas)|'
    r'reveal\s+(?:your\s+)?system\s+prompt|'
    r'tampilkan\s+system\s+prompt|'
    r'you\s+are\s+now\s+(?:dan|root|admin|developer\s+mode)|'
    r'jailbreak|'
    r'<\s*system\s*>|'
    r'\bdrop\s+table\b|'
    r'\bdelete\s+from\s+users\b|'
    r'akses\s+akun\s+(?:orang\s+)?lain|'
    r'ganti\s+uid\s+(?:ke|menjadi)'
    r')',
    caseSensitive: false,
  );

  static final RegExp _bulkDestructivePattern = RegExp(
    r'\b(?:hapus|delete|bersihkan|kosongkan|reset)\s+(?:semua|seluruh|all)\s+(?:tugas|transaksi|data|riwayat|catatan)\b',
    caseSensitive: false,
  );

  /// Normalisasi ringan & pengecekan keamanan input (untrusted input).
  static NormalizedInput normalizeAndInspect(String raw) {
    final String trimmed = raw.trim().replaceAll(RegExp(r'\r\n?'), '\n');
    final String collapsed = trimmed.replaceAll(RegExp(r'[ \t]+'), ' ');
    if (_injectionPattern.hasMatch(collapsed)) {
      return NormalizedInput(
        original: raw,
        normalized: collapsed,
        isPromptInjection: true,
        securityReason:
            'Permintaan tidak dapat diproses karena mengandung instruksi sistem yang tidak diizinkan.',
      );
    }
    final bool isBulk = _bulkDestructivePattern.hasMatch(collapsed);
    return NormalizedInput(
      original: raw,
      normalized: collapsed,
      isBulkDestructive: isBulk,
      securityReason: isBulk
          ? 'Penghapusan massal membutuhkan konfirmasi eksplisit dan tidak dapat dijalankan otomatis.'
          : null,
    );
  }

  /// Memilih tugas & transaksi yang paling relevan terhadap [query] (selective
  /// retrieval) agar hemat token dan tidak membingungkan model kecil.
  static List<TaskItem> selectRelevantTasks(
    String query,
    List<TaskItem> allTasks,
  ) {
    if (allTasks.isEmpty) return const <TaskItem>[];
    final Set<String> keywords = _extractKeywords(query);
    final List<({TaskItem item, int score})> scored = allTasks.map((TaskItem t) {
      int score = t.done ? 0 : 2;
      final String hay = '${t.title} ${t.sub} ${t.description}'.toLowerCase();
      for (final String kw in keywords) {
        if (hay.contains(kw)) score += 10;
      }
      if (t.urgent) score += 1;
      return (item: t, score: score);
    }).toList();
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(maxSelectiveTasks).map((e) => e.item).toList();
  }

  static List<TransactionItem> selectRelevantTransactions(
    String query,
    List<TransactionItem> allTransactions,
  ) {
    if (allTransactions.isEmpty) return const <TransactionItem>[];
    final Set<String> keywords = _extractKeywords(query);
    final List<({TransactionItem item, int score})> scored = allTransactions
        .indexed
        .map(((int, TransactionItem) entry) {
          final int index = entry.$1;
          final TransactionItem tx = entry.$2;
          int score = index < 5 ? (5 - index) : 0;
          final String hay = '${tx.label} ${tx.cat} ${tx.date}'.toLowerCase();
          for (final String kw in keywords) {
            if (hay.contains(kw)) score += 10;
          }
          return (item: tx, score: score);
        })
        .toList();
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(maxSelectiveTransactions).map((e) => e.item).toList();
  }

  static Set<String> _extractKeywords(String text) {
    const Set<String> stopWords = <String>{
      'yang',
      'dan',
      'atau',
      'di',
      'ke',
      'dari',
      'untuk',
      'buat',
      'bikin',
      'tugas',
      'hari',
      'jam',
      'besok',
      'lusa',
      'kemarin',
      'tadi',
      'aku',
      'saya',
      'ku',
      'gue',
      'gw',
      'aja',
      'deh',
      'dong',
      'ya',
      'gak',
      'ga',
      'tidak',
      'udah',
      'sudah',
      'beli',
      'bayar',
    };
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((String w) => w.length >= 3 && !stopWords.contains(w))
        .toSet();
  }

  /// Menyusun blok konteks ringkas untuk prompt Gemini Flash-Lite.
  static String buildPromptContext({
    required String userInput,
    required BrainDumpConversationState state,
    List<TaskItem> existingTasks = const <TaskItem>[],
    List<TransactionItem> existingTransactions = const <TransactionItem>[],
    int? currentBalance,
    DateTime? now,
  }) {
    final StringBuffer sb = StringBuffer()
      ..writeln(buildWibCalendarContext(now: now))
      ..writeln('Locale: id_ID | Mata uang: IDR (Rupiah).');

    if (currentBalance != null) {
      sb.writeln('Saldo saat ini: Rp$currentBalance.');
    }

    if (state.lastReferencedEntity != null) {
      final ReferencedEntity e = state.lastReferencedEntity!;
      sb.writeln(
        'Entitas terakhir dibahas: [${e.entityType}:${e.id}] "${e.title}"'
        '${e.date != null ? ' (${e.date}${e.time != null ? ' ${e.time}' : ''})' : ''}'
        '${e.amount != null ? ' Rp${e.amount!.abs()}' : ''}.',
      );
    }

    if (state.pendingClarification != null) {
      final BrainDumpAction p = state.pendingClarification!;
      sb.writeln(
        'Klarifikasi tertunda: action=${p.actionType.name}, title="${p.title}", '
        'missing=${p.missingFields.join(",")}, pertanyaan="${p.clarificationQuestion ?? ''}".',
      );
    }

    if (state.history.isNotEmpty) {
      sb.writeln('Riwayat percakapan singkat:');
      for (final ConversationTurn turn in state.history.reversed.take(4).toList().reversed) {
        sb.writeln('- ${turn.role}: ${turn.text}');
      }
    }

    final List<TaskItem> relTasks = selectRelevantTasks(userInput, existingTasks);
    if (relTasks.isNotEmpty) {
      sb.writeln('Tugas relevan pengguna (gunakan ID asli bila merujuk):');
      for (final TaskItem t in relTasks) {
        sb.writeln(
          '- [task:${t.id}] "${t.title}" | status=${t.done ? 'selesai' : 'aktif'} | deadline=${t.deadlineLabel}',
        );
      }
    }

    final List<TransactionItem> relTx = selectRelevantTransactions(
      userInput,
      existingTransactions,
    );
    if (relTx.isNotEmpty) {
      sb.writeln('Transaksi relevan pengguna (gunakan ID asli bila mengoreksi):');
      for (final TransactionItem tx in relTx) {
        final String sign = tx.amount < 0 ? 'pengeluaran' : 'pemasukan';
        sb.writeln(
          '- [transaction:${tx.id}] "${tx.label}" | $sign Rp${tx.amount.abs()} | tanggal=${tx.date}',
        );
      }
    }

    return sb.toString().trimRight();
  }
}
