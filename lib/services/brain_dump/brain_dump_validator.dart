import '../../data/models.dart';
import '../brain_dump_ai_service.dart';
import 'brain_dump_models.dart';
import 'financial_parser.dart';
import 'temporal_resolver.dart';

/// Lapisan validasi deterministik, pembersihan judul/deskripsi, deteksi
/// ambiguitas, dan penegakan aturan bisnis sebelum aksi menyentuh database.
class BrainDumpValidator {
  BrainDumpValidator._();

  static const List<String> expenseCategories = <String>[
    'Makan & Minum',
    'Hiburan',
    'Transport',
    'Belanja',
    'Lainnya',
  ];

  static const List<String> incomeCategories = <String>[
    'Gaji',
    'Kiriman',
    'Freelance',
    'Lainnya',
  ];

  static const List<String> taskCategories = <String>[
    'Tugas Kuliah',
    'Pribadi',
    'Laundry',
    'Olahraga',
    'Organisasi',
    'Keuangan',
    'Lainnya',
  ];

  /// Menghasilkan judul yang ringkas, natural, dan bebas kata pengantar maupun
  /// potongan tanggal/jam yang berulang.
  ///
  /// Contoh:
  /// - "Buat tugas hari Senin grafkom" -> "Tugas Grafkom"
  /// - "Besok malam kerjain laporan praktikum jaringan komputer"
  ///   -> "Kerjakan Laporan Praktikum Jaringan Komputer"
  static String cleanTitle(
    String raw, {
    required bool isTask,
    String? fallbackCategory,
  }) {
    String text = raw.trim();

    // Hapus kata pengantar perintah di awal
    text = text
        .replaceFirst(
          RegExp(
            r'^(?:tolong|coba|mohon|bantu|plis|please|eh|oi|hey)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .replaceFirst(
          RegExp(
            r'^(?:buat(?:kan|in)?|bikin(?:kan|in)?|tambah(?:kan|in)?|catat(?:kan|in)?|masukk?an|inget(?:in|kan)?(?:\s+aku)?|jangan\s+lupa|ada|harus|perlu|wajib|mau|pengen|ingin)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .trim();

    // Normalisasi verba informal umum di awal judul tugas
    if (isTask) {
      text = text.replaceFirstMapped(
        RegExp(r'^kerjain\b', caseSensitive: false),
        (_) => 'Kerjakan',
      );
      text = text.replaceFirstMapped(
        RegExp(r'^kumpulin\b', caseSensitive: false),
        (_) => 'Kumpulkan',
      );
      text = text.replaceFirstMapped(
        RegExp(r'^tgs\b', caseSensitive: false),
        (_) => 'Tugas',
      );
      text = text.replaceFirstMapped(
        RegExp(r'^prak\b', caseSensitive: false),
        (_) => 'Praktikum',
      );
    }

    // Hapus ekspresi tanggal & jam agar judul bersih ("Buat tugas hari Senin grafkom" -> "Tugas Grafkom")
    text = text
        .replaceAll(
          RegExp(
            r"\b(?:untuk\s+|pada\s+|sebelum\s+|di\s+)?(?:hari\s+)?(?:senin|selasa|rabu|kamis|jum'?at|sabtu|minggu|ahad)(?:\s+(?:depan|besok|ini|kemarin|kmrn|lalu))?\b",
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'\b(?:hari\s+ini|besok|bsk|lusa|kemarin\s+lusa|kemarin|kmrn|tadi\s+(?:pagi|siang|sore|malam)|nanti\s+(?:pagi|siang|sore|malam)|malam\s+ini|sore\s+ini|semalam|tadi|minggu\s+depan|akhir\s+pekan|akhir\s+bulan|awal\s+bulan\s+depan)\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'\b(?:pagi|siang|sore|malam)\b(?=\s+(?:kerjakan|kerjain|belajar|rapat|meeting|kumpul))',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'\b(?:jam|pukul|pk\.?)\s*\d{1,2}(?:[:.]\d{2})?(?:\s*(?:kurang|lewat|lebih)\s*(?:\d{1,2}|seperempat))?(?:\s*(?:pagi|siang|sore|malam))?\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'\bsetengah\s+\d{1,2}(?:\s*(?:pagi|siang|sore|malam))?\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'\b(?:tanggal|tgl\.?)\s+\d{1,2}(?:\s+bulan\s+(?:ini|depan|lalu))?\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(r'\b\d{1,2}\s+(?:januari|jan|februari|feb|maret|mar|april|apr|mei|juni|jun|juli|jul|agustus|agu|ags|september|sept|sep|oktober|okt|november|nov|desember|des)(?:\s+\d{4})?\b', caseSensitive: false),
          ' ',
        )
        .replaceAll(
          RegExp(r'\b(?:\d{1,3}|satu|dua|tiga|empat|lima)\s+(?:hari|minggu)\s+(?:lagi|lalu)\b', caseSensitive: false),
          ' ',
        );

    // Jika bukan tugas (transaksi), hapus nominal dari judul agar rapi
    if (!isTask) {
      text = text
          .replaceAll(
            RegExp(
              r'(?:rp\.?\s*)?\d+(?:[.,]\d+)?\s*(?:juta|jt|ribuan|ribu|rebu|rb|k)\b',
              caseSensitive: false,
            ),
            ' ',
          )
          .replaceAll(RegExp(r'\brp\.?\s*\d[\d.,]*\b', caseSensitive: false), ' ')
          .replaceAll(RegExp(r'\b\d{1,3}(?:\.\d{3})+\b'), ' ');
    }

    // Rapikan tanda baca & kata hubung menggantung di awal/akhir
    text = text
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceFirst(RegExp(r'^[,.:;\-\s]+'), '')
        .replaceFirst(RegExp(r'[,.:;\-\s]+$'), '')
        .replaceFirst(RegExp(r'^(?:untuk|pada|sebelum|di|aja|deh|dong)\s+', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s+(?:untuk|pada|sebelum|di|aja|deh|dong)$', caseSensitive: false), '')
        .trim();

    if (isTask) {
      text = text.replaceFirstMapped(
        RegExp(r'^kerjain\b', caseSensitive: false),
        (_) => 'Kerjakan',
      );
      text = text.replaceFirstMapped(
        RegExp(r'^kumpulin\b', caseSensitive: false),
        (_) => 'Kumpulkan',
      );
      text = text.replaceFirstMapped(
        RegExp(r'^tgs\b', caseSensitive: false),
        (_) => 'Tugas',
      );
      text = text.replaceFirstMapped(
        RegExp(r'^prak\b', caseSensitive: false),
        (_) => 'Praktikum',
      );
    }

    if (text.isEmpty) {
      final String fb = (fallbackCategory ?? '').trim();
      if (fb.isNotEmpty) {
        return isTask ? 'Tugas $fb' : fb;
      }
      return isTask ? 'Tugas Baru' : 'Transaksi';
    }

    return _toSmartTitleCase(text);
  }

  static String _toSmartTitleCase(String input) {
    const Set<String> keepAcronyms = <String>{
      'AI',
      'UI',
      'UX',
      'API',
      'UTS',
      'UAS',
      'KRS',
      'BEM',
      'PLN',
      'BCA',
      'BRI',
      'BNI',
      'HP',
      'QRIS',
      'SQL',
      'PDF',
      'PPT',
      'USU',
      'DANA',
      'OVO',
    };
    const Set<String> minorWords = <String>{
      'dan',
      'atau',
      'di',
      'ke',
      'dari',
      'untuk',
      'pada',
      'yang',
      'buat',
      'dengan',
    };
    final List<String> words = input.split(' ');
    return words.indexed.map(((int, String) entry) {
      final int idx = entry.$1;
      final String word = entry.$2;
      if (word.isEmpty) return word;
      final String upper = word.toUpperCase();
      if (keepAcronyms.contains(upper)) {
        return upper;
      }
      final String lower = word.toLowerCase();
      if (idx > 0 && minorWords.contains(lower)) {
        return lower;
      }
      return '${word[0].toUpperCase()}${word.substring(1)}';
    }).join(' ');
  }

  /// Menghapus deskripsi generik/halusinasi. Mengembalikan `null` jika tidak
  /// ada informasi tambahan yang benar-benar diberikan pengguna.
  static String? cleanDescription(String? rawDesc, String title) {
    final String desc = (rawDesc ?? '').trim();
    if (desc.isEmpty) return null;
    final String lower = desc.toLowerCase();
    // Tolak deskripsi template/generik yang tidak menambah informasi
    if (lower.startsWith('jadwal ') && lower.contains(' pada ')) {
      return null;
    }
    if (lower == title.toLowerCase()) {
      return null;
    }
    return desc;
  }

  /// Memvalidasi dan memperbaiki [BrainDumpAction] secara deterministik.
  static BrainDumpAction validateAction(
    BrainDumpAction action, {
    required List<TaskItem> existingTasks,
    required List<TransactionItem> existingTransactions,
    DateTime? now,
  }) {
    // 1. Jika action adalah unsupported / clarify / query, langsung kembalikan aman
    if (action.actionType == BrainDumpActionType.unsupported ||
        action.actionType == BrainDumpActionType.clarify ||
        action.actionType == BrainDumpActionType.queryTasks ||
        action.actionType == BrainDumpActionType.queryFinance) {
      return action;
    }

    final String source = action.sourceSegment.isNotEmpty
        ? action.sourceSegment
        : action.title;

    // 2. Validasi CREATE TRANSACTION
    if (action.actionType == BrainDumpActionType.createTransaction) {
      final FinancialInterpretation fin = FinancialParser.interpret(source);

      // Cegah rencana pembelian tercatat sebagai pengeluaran aktual!
      if (fin.kind == FinancialKind.plannedExpense) {
        final TemporalResolution temporal = TemporalResolver.reconcileWithAi(
          sourceText: source,
          aiDate: action.resolvedDate,
          aiTime: action.resolvedTime,
          now: now,
          context: TemporalContext.task,
        );
        return action.copyWith(
          actionType: BrainDumpActionType.createTask,
          entityType: 'task',
          itemType: BrainDumpItemType.task,
          title: cleanTitle(action.title, isTask: true, fallbackCategory: 'Keuangan'),
          description: cleanDescription(action.description, action.title),
          category: 'Keuangan',
          clearAmount: true,
          resolvedDate: temporal.isoDate,
          resolvedTime: temporal.hhmm,
          assumptions: <String>[
            ...action.assumptions,
            'Diubah menjadi Tugas karena merupakan rencana pembelian di masa depan.',
          ],
        );
      }

      // Cegah jenis keuangan yang belum didukung aplikasi (transfer internal, utang, piutang)
      if (fin.kind == FinancialKind.internalTransfer ||
          fin.kind == FinancialKind.debt ||
          fin.kind == FinancialKind.receivable) {
        return action.copyWith(
          actionType: BrainDumpActionType.unsupported,
          status: BrainDumpActionStatus.unsupported,
          clarificationQuestion: fin.reason,
        );
      }

      if (fin.kind == FinancialKind.cancelled || fin.kind == FinancialKind.query) {
        return action.copyWith(
          intent: BrainDumpIntent.noop,
          status: BrainDumpActionStatus.rejected,
        );
      }

      // Validasi nominal wajib untuk transaksi
      final int? resolvedAmount = action.amount ?? fin.parsedAmount?.amount;
      final bool isApprox =
          action.isApproximateAmount || (fin.parsedAmount?.isApproximate ?? false);
      final bool isIncome = action.itemType == BrainDumpItemType.income;
      final String category = _normalizeFinanceCategory(
        action.category,
        source: source,
        isIncome: isIncome,
      );
      final String title = cleanTitle(
        action.title,
        isTask: false,
        fallbackCategory: category,
      );

      final TemporalResolution temporal = TemporalResolver.reconcileWithAi(
        sourceText: source,
        aiDate: action.resolvedDate,
        now: now,
        context: TemporalContext.transaction,
      );

      if (temporal.hasDayDateConflict) {
        return action.copyWith(
          title: title,
          amount: resolvedAmount,
          category: category,
          status: BrainDumpActionStatus.needsClarification,
          ambiguityReason: 'Konflik hari dan tanggal.',
          clarificationQuestion: temporal.conflictMessage,
        );
      }

      if (resolvedAmount == null || resolvedAmount <= 0) {
        return action.copyWith(
          title: title,
          category: category,
          resolvedDate: temporal.isoDate,
          missingFields: const <String>['amount'],
          status: BrainDumpActionStatus.needsClarification,
          ambiguityReason: 'Nominal transaksi belum disebutkan.',
          clarificationQuestion:
              'Berapa nominal ${isIncome ? 'pemasukan' : 'pengeluaran'} untuk "$title"?',
        );
      }

      return action.copyWith(
        title: title,
        description: cleanDescription(action.description, title),
        amount: resolvedAmount,
        isApproximateAmount: isApprox,
        category: category,
        resolvedDate: temporal.isoDate,
        assumptions: isApprox
            ? <String>[
                ...action.assumptions,
                'Nominal bersifat perkiraan dari input pengguna.',
              ]
            : action.assumptions,
        status: BrainDumpActionStatus.ready,
      );
    }

    // 3. Validasi CREATE TASK
    if (action.actionType == BrainDumpActionType.createTask) {
      final TemporalResolution temporal = TemporalResolver.reconcileWithAi(
        sourceText: source,
        aiDate: action.resolvedDate,
        aiTime: action.resolvedTime,
        now: now,
        context: TemporalContext.task,
      );

      final String category = _normalizeTaskCategory(action.category, source);
      final String title = cleanTitle(
        action.title,
        isTask: true,
        fallbackCategory: category,
      );
      final String? desc = cleanDescription(action.description, title);

      if (temporal.hasDayDateConflict) {
        return action.copyWith(
          title: title,
          description: desc,
          clearDescription: desc == null,
          category: category,
          status: BrainDumpActionStatus.needsClarification,
          ambiguityReason: 'Konflik hari dan tanggal.',
          clarificationQuestion: temporal.conflictMessage,
        );
      }

      final List<String> assumptions = List<String>.of(action.assumptions);
      if (temporal.isConditional) {
        assumptions.add(
          'Catatan: aplikasi belum dapat memantau kondisi eksternal secara otomatis.',
        );
      }
      if (temporal.recurrence != null) {
        assumptions.add(
          'Pola berulang (${temporal.recurrence}) dicatat pada jadwal berikutnya; pengulangan otomatis belum tersedia.',
        );
      }

      return action.copyWith(
        title: title,
        description: desc,
        clearDescription: desc == null,
        category: category,
        resolvedDate: temporal.isoDate,
        clearResolvedDate: temporal.isoDate == null,
        resolvedTime: temporal.hhmm,
        clearResolvedTime: temporal.hhmm == null,
        recurrence: temporal.recurrence ?? action.recurrence,
        assumptions: assumptions,
        status: BrainDumpActionStatus.ready,
      );
    }

    // 4. Validasi UPDATE / COMPLETE / DELETE TASK (ownership & ambiguity check)
    if (action.actionType == BrainDumpActionType.updateTask ||
        action.actionType == BrainDumpActionType.completeTask ||
        action.actionType == BrainDumpActionType.deleteTask) {
      if (action.entityId == null ||
          !existingTasks.any((TaskItem t) => t.id == action.entityId)) {
        final List<TaskItem> matches = _findMatchingTasks(
          action.title.isNotEmpty ? action.title : source,
          existingTasks,
        );
        if (matches.isEmpty) {
          return action.copyWith(
            status: BrainDumpActionStatus.needsClarification,
            missingFields: const <String>['entityId'],
            ambiguityReason: 'Tugas yang dimaksud tidak ditemukan.',
            clarificationQuestion:
                'Tugas mana yang kamu maksud? Tidak ditemukan tugas yang cocok.',
          );
        }
        if (matches.length > 1) {
          final String options = matches
              .take(3)
              .map((TaskItem t) => '"${t.title}" (${t.deadlineLabel})')
              .join(' atau ');
          return action.copyWith(
            status: BrainDumpActionStatus.needsClarification,
            candidateEntityIds: matches.map((TaskItem t) => t.id).toList(),
            ambiguityReason: 'Ditemukan lebih dari satu tugas serupa.',
            clarificationQuestion:
                'Ada ${matches.length} tugas yang mirip: $options. Yang mana yang kamu maksud?',
          );
        }
        action = action.copyWith(
          entityId: matches.first.id,
          title: matches.first.title,
        );
      }

      if (action.actionType == BrainDumpActionType.updateTask) {
        final TemporalResolution temporal = TemporalResolver.reconcileWithAi(
          sourceText: source,
          aiDate: action.resolvedDate,
          aiTime: action.resolvedTime,
          now: now,
          context: TemporalContext.task,
        );
        if (temporal.hasDayDateConflict) {
          return action.copyWith(
            status: BrainDumpActionStatus.needsClarification,
            clarificationQuestion: temporal.conflictMessage,
          );
        }
        if (temporal.isoDate == null &&
            temporal.hhmm == null &&
            action.description == null) {
          return action.copyWith(
            status: BrainDumpActionStatus.needsClarification,
            missingFields: const <String>['dueDate'],
            clarificationQuestion:
                'Mau dipindahkan ke tanggal atau jam berapa untuk "${action.title}"?',
          );
        }
        return action.copyWith(
          resolvedDate: temporal.isoDate,
          resolvedTime: temporal.hhmm,
          status: BrainDumpActionStatus.ready,
        );
      }

      if (action.actionType == BrainDumpActionType.deleteTask) {
        return action.copyWith(
          status: BrainDumpActionStatus.needsConfirmation,
          clarificationQuestion:
              'Yakin ingin menghapus tugas "${action.title}"?',
        );
      }

      return action.copyWith(status: BrainDumpActionStatus.ready);
    }

    // 5. Validasi UPDATE / DELETE TRANSACTION
    if (action.actionType == BrainDumpActionType.updateTransaction ||
        action.actionType == BrainDumpActionType.deleteTransaction) {
      if (action.entityId == null ||
          !existingTransactions.any(
            (TransactionItem tx) => tx.id == action.entityId,
          )) {
        final List<TransactionItem> matches = _findMatchingTransactions(
          action.title.isNotEmpty ? action.title : source,
          existingTransactions,
        );
        if (matches.isEmpty) {
          return action.copyWith(
            status: BrainDumpActionStatus.needsClarification,
            missingFields: const <String>['entityId'],
            clarificationQuestion:
                'Transaksi mana yang ingin kamu ubah? Tidak ditemukan catatan yang cocok.',
          );
        }
        if (matches.length > 1) {
          final String options = matches
              .take(3)
              .map((TransactionItem tx) => '"${tx.label}" (Rp${tx.amount.abs()})')
              .join(' atau ');
          return action.copyWith(
            status: BrainDumpActionStatus.needsClarification,
            candidateEntityIds: matches.map((TransactionItem tx) => tx.id).toList(),
            clarificationQuestion:
                'Ada ${matches.length} transaksi serupa: $options. Yang mana yang kamu maksud?',
          );
        }
        action = action.copyWith(
          entityId: matches.first.id,
          title: matches.first.label,
        );
      }

      if (action.actionType == BrainDumpActionType.deleteTransaction) {
        return action.copyWith(
          status: BrainDumpActionStatus.needsConfirmation,
          clarificationQuestion:
              'Yakin ingin menghapus transaksi "${action.title}"?',
        );
      }
      return action.copyWith(status: BrainDumpActionStatus.ready);
    }

    return action;
  }

  static String _normalizeFinanceCategory(
    String? candidate, {
    required String source,
    required bool isIncome,
  }) {
    final List<String> allowed = isIncome ? incomeCategories : expenseCategories;
    final String trimmed = (candidate ?? '').trim();
    if (allowed.contains(trimmed)) return trimmed;
    final FinancialInterpretation fin = FinancialParser.interpret(source);
    if (fin.suggestedCategory != null &&
        allowed.contains(fin.suggestedCategory)) {
      return fin.suggestedCategory!;
    }
    return 'Lainnya';
  }

  static String _normalizeTaskCategory(String? candidate, String source) {
    final String trimmed = (candidate ?? '').trim();
    if (taskCategories.contains(trimmed)) return trimmed;
    final String lower = source.toLowerCase();
    if (RegExp(
      r'\b(?:kuliah|matkul|praktikum|prak|laporan|kuis|quiz|ujian|uts|uas|skripsi|grafkom|metopel|dosen|kampus|tugas|tgs)\b',
    ).hasMatch(lower)) {
      return 'Tugas Kuliah';
    }
    if (RegExp(r'\b(?:bayar|kos|listrik|uang|transfer|tagihan|belanja|beli)\b')
        .hasMatch(lower)) {
      return 'Keuangan';
    }
    if (RegExp(r'\b(?:rapat|meeting|bem|organisasi|himpunan|panitia|proker)\b')
        .hasMatch(lower)) {
      return 'Organisasi';
    }
    if (RegExp(r'\b(?:laundry|cuci|setrika)\b').hasMatch(lower)) {
      return 'Laundry';
    }
    if (RegExp(r'\b(?:olahraga|lari|jogging|gym|futsal|badminton)\b')
        .hasMatch(lower)) {
      return 'Olahraga';
    }
    return 'Pribadi';
  }

  static List<TaskItem> _findMatchingTasks(String query, List<TaskItem> tasks) {
    final Set<String> terms = query
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where(
          (String w) =>
              w.length >= 3 &&
              !<String>{
                'tugas',
                'tgs',
                'yang',
                'tadi',
                'pindah',
                'pindahin',
                'ubah',
                'ganti',
                'hapus',
                'selesai',
                'udah',
                'siap',
                'aja',
              }.contains(w),
        )
        .toSet();
    if (terms.isEmpty) return const <TaskItem>[];
    return tasks.where((TaskItem t) {
      final String hay = '${t.title} ${t.description}'.toLowerCase();
      return terms.any(hay.contains);
    }).toList();
  }

  static List<TransactionItem> _findMatchingTransactions(
    String query,
    List<TransactionItem> txs,
  ) {
    final Set<String> terms = query
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where(
          (String w) =>
              w.length >= 3 &&
              !<String>{
                'yang',
                'tadi',
                'bukan',
                'jadi',
                'ubah',
                'ganti',
                'ralat',
                'hapus',
                'transaksi',
              }.contains(w),
        )
        .toSet();
    if (terms.isEmpty) return const <TransactionItem>[];
    return txs.where((TransactionItem tx) {
      final String hay = '${tx.label} ${tx.cat}'.toLowerCase();
      return terms.any(hay.contains);
    }).toList();
  }
}
