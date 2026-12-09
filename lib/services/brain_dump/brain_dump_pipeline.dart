import '../../data/id_generator.dart';
import '../../data/models.dart';
import '../../utils/format.dart';
import '../../utils/task_schedule.dart';
import '../brain_dump_ai_service.dart';
import 'brain_dump_context_builder.dart';
import 'brain_dump_models.dart';
import 'brain_dump_validator.dart';
import 'financial_parser.dart';
import 'temporal_resolver.dart';

/// Kontrak pemanggilan LLM agar pipeline mudah diuji secara deterministik
/// (mock/fixture) maupun dengan Gemini Flash-Lite aktual.
typedef BrainDumpAiCaller = Future<List<BrainDumpItem>> Function(
  String userInput, {
  String? contextBlock,
});

/// Pipeline pemrosesan AI Brain Dump 14-tahap yang menggabungkan:
/// 1. Input normalization & security guard
/// 2. Selective context building (WIB + memori percakapan + entitas relevan)
/// 3. Pending clarification continuation & follow-up reference resolution
/// 4. Query / simulation handling (tanpa mutasi DB)
/// 5. Single-call Gemini Flash-Lite + fallback deterministik
/// 6. Temporal resolution, financial interpretation, & deterministic validation
/// 7. Natural language response generation berdasarkan hasil aktual.
class BrainDumpPipeline {
  final BrainDumpAiCaller? aiCaller;

  const BrainDumpPipeline({this.aiCaller});

  Future<BrainDumpPipelineResult> process({
    required String input,
    BrainDumpConversationState state = const BrainDumpConversationState(),
    List<TaskItem> existingTasks = const <TaskItem>[],
    List<TransactionItem> existingTransactions = const <TransactionItem>[],
    int? currentBalance,
    DateTime? now,
  }) async {
    final DateTime ref = now ?? nowInWib();

    // 1. Input normalization & security check (prompt injection / bulk destructive)
    final NormalizedInput inspected =
        BrainDumpContextBuilder.normalizeAndInspect(input);
    if (inspected.normalized.isEmpty) {
      return BrainDumpPipelineResult(
        actions: const <BrainDumpAction>[],
        draftItems: const <BrainDumpItem>[],
        assistantMessage: 'Tuliskan catatan, tugas, atau transaksimu terlebih dahulu.',
        nextState: state,
      );
    }
    if (inspected.isBlocked) {
      return BrainDumpPipelineResult(
        actions: const <BrainDumpAction>[],
        draftItems: const <BrainDumpItem>[],
        assistantMessage: inspected.securityReason!,
        nextState: state,
        blockedBySecurity: true,
      );
    }
    if (inspected.isBulkDestructive) {
      final BrainDumpAction confirmBulk = BrainDumpAction(
        actionId: newDocumentId(),
        intent: BrainDumpIntent.delete,
        actionType: BrainDumpActionType.unsupported,
        entityType: 'none',
        status: BrainDumpActionStatus.needsConfirmation,
        clarificationQuestion: inspected.securityReason,
        sourceSegment: inspected.normalized,
      );
      return BrainDumpPipelineResult(
        actions: <BrainDumpAction>[confirmBulk],
        draftItems: const <BrainDumpItem>[],
        assistantMessage: inspected.securityReason!,
        clarificationQuestion: inspected.securityReason,
        pendingClarification: confirmBulk,
        nextState: _recordTurn(state, inspected.normalized, inspected.securityReason!, ref),
      );
    }

    final String cleanInput = inspected.normalized;

    // 2. Jika ada klarifikasi tertunda, lanjutkan pending action tanpa mengulang
    if (state.pendingClarification != null) {
      final BrainDumpPipelineResult? continued = _resolvePendingClarification(
        answer: cleanInput,
        pending: state.pendingClarification!,
        state: state,
        existingTasks: existingTasks,
        existingTransactions: existingTransactions,
        now: ref,
      );
      if (continued != null) {
        return continued;
      }
    }

    // 3. Pertanyaan / simulasi (read-only, tidak boleh mutasi DB)
    final BrainDumpPipelineResult? queryResult = _tryHandleQuery(
      input: cleanInput,
      state: state,
      existingTasks: existingTasks,
      existingTransactions: existingTransactions,
      currentBalance: currentBalance,
      now: ref,
    );
    if (queryResult != null) {
      return queryResult;
    }

    // 4. Negasi / pembatalan global ("Jangan buat tugas grafkom dulu", "Eh gak jadi beli")
    if (_isGlobalNegation(cleanInput)) {
      const String msg = 'Siap, tidak ada data yang dicatat.';
      return BrainDumpPipelineResult(
        actions: <BrainDumpAction>[
          BrainDumpAction(
            actionId: newDocumentId(),
            intent: BrainDumpIntent.noop,
            actionType: BrainDumpActionType.unsupported,
            entityType: 'none',
            status: BrainDumpActionStatus.rejected,
            sourceSegment: cleanInput,
          ),
        ],
        draftItems: const <BrainDumpItem>[],
        assistantMessage: msg,
        nextState: _recordTurn(state, cleanInput, msg, ref),
      );
    }

    // 5. Follow-up percakapan / koreksi / selesaikan / hapus entitas yang ada
    final BrainDumpPipelineResult? followUp = _tryHandleFollowUpOrMutation(
      input: cleanInput,
      state: state,
      existingTasks: existingTasks,
      existingTransactions: existingTransactions,
      now: ref,
    );
    if (followUp != null) {
      return followUp;
    }

    // 6. Selective Context Building + Single-call Gemini Flash-Lite (bila tersedia)
    final String contextBlock = BrainDumpContextBuilder.buildPromptContext(
      userInput: cleanInput,
      state: state,
      existingTasks: existingTasks,
      existingTransactions: existingTransactions,
      currentBalance: currentBalance,
      now: ref,
    );

    List<BrainDumpAction> rawActions = <BrainDumpAction>[];
    bool usedAi = false;
    final List<String> warnings = <String>[];

    if (aiCaller != null) {
      try {
        final List<BrainDumpItem> aiItems = await aiCaller!(
          cleanInput,
          contextBlock: contextBlock,
        );
        usedAi = true;
        rawActions = _actionsFromAiItems(aiItems, cleanInput);
      } catch (error) {
        warnings.add('Fallback ke analisis lokal karena AI tidak tersedia: $error');
      }
    }

    // Jika AI tidak tersedia atau tidak mengembalikan item, jalankan engine lokal.
    // Jika AI hanya mengembalikan sebagian item dari kalimat multi-klausa
    // (mis. "beli game FM27 50k dan terus beli makan 32000" -> AI lupa item kedua),
    // lengkapi item yang terlewat secara deterministik tanpa menduplikasi.
    if (rawActions.isEmpty) {
      rawActions = _parseLocally(cleanInput, now: ref);
    } else if (usedAi) {
      rawActions = _mergeMissingLocalActions(
        aiActions: rawActions,
        input: cleanInput,
        now: ref,
      );
    }

    // 7. Deterministic Validation Layer pada setiap action
    final List<BrainDumpAction> validated = rawActions
        .map(
          (BrainDumpAction a) => BrainDumpValidator.validateAction(
            a,
            existingTasks: existingTasks,
            existingTransactions: existingTransactions,
            now: ref,
          ),
        )
        .where((BrainDumpAction a) => a.status != BrainDumpActionStatus.rejected)
        .toList();

    return _finalizeResult(
      input: cleanInput,
      actions: validated,
      state: state,
      now: ref,
      usedAi: usedAi,
      warnings: warnings,
    );
  }

  /// Melanjutkan pending clarification dari giliran sebelumnya.
  BrainDumpPipelineResult? _resolvePendingClarification({
    required String answer,
    required BrainDumpAction pending,
    required BrainDumpConversationState state,
    required List<TaskItem> existingTasks,
    required List<TransactionItem> existingTransactions,
    required DateTime now,
  }) {
    final String lower = answer.toLowerCase();
    if (RegExp(r'\b(?:batal|cancel|gak\s+jadi|ga\s+jadi|tidak\s+jadi)\b')
        .hasMatch(lower)) {
      const String msg = 'Baik, tindakan sebelumnya dibatalkan.';
      return BrainDumpPipelineResult(
        actions: const <BrainDumpAction>[],
        draftItems: const <BrainDumpItem>[],
        assistantMessage: msg,
        nextState: _recordTurn(
          state.copyWith(clearPendingClarification: true),
          answer,
          msg,
          now,
        ),
      );
    }

    // Kasus 1: Konfirmasi penghapusan ("ya", "hapus", "lanjut")
    if (pending.needsConfirmation &&
        RegExp(r'^(?:ya|iya|yup|ok|oke|hapus|lanjut|setuju)\b').hasMatch(lower)) {
      final BrainDumpAction confirmed = pending.copyWith(
        status: BrainDumpActionStatus.ready,
      );
      return _finalizeResult(
        input: answer,
        actions: <BrainDumpAction>[confirmed],
        state: state.copyWith(clearPendingClarification: true),
        now: now,
        usedAi: false,
      );
    }

    // Kasus 2: Klarifikasi nominal transaksi yang hilang
    if (pending.missingFields.contains('amount')) {
      final ParsedAmount? parsed = FinancialParser.parseAmount(answer);
      if (parsed != null) {
        final BrainDumpAction updated = BrainDumpValidator.validateAction(
          pending.copyWith(
            amount: parsed.amount,
            isApproximateAmount: parsed.isApproximate,
            missingFields: const <String>[],
            status: BrainDumpActionStatus.ready,
          ),
          existingTasks: existingTasks,
          existingTransactions: existingTransactions,
          now: now,
        );
        return _finalizeResult(
          input: answer,
          actions: <BrainDumpAction>[updated],
          state: state.copyWith(clearPendingClarification: true),
          now: now,
          usedAi: false,
        );
      }
    }

    // Kasus 3: Klarifikasi tanggal/jam tujuan update
    if (pending.missingFields.contains('dueDate')) {
      final TemporalResolution t = TemporalResolver.resolve(
        answer,
        now: now,
        context: TemporalContext.task,
      );
      if (t.hasAny) {
        final BrainDumpAction updated = pending.copyWith(
          resolvedDate: t.isoDate,
          resolvedTime: t.hhmm,
          missingFields: const <String>[],
          status: BrainDumpActionStatus.ready,
        );
        return _finalizeResult(
          input: answer,
          actions: <BrainDumpAction>[updated],
          state: state.copyWith(clearPendingClarification: true),
          now: now,
          usedAi: false,
        );
      }
    }

    // Kasus 4: Disambiguasi di antara beberapa kandidat entitas
    if (pending.candidateEntityIds.isNotEmpty) {
      for (final String id in pending.candidateEntityIds) {
        final TaskItem? task =
            existingTasks.where((TaskItem t) => t.id == id).firstOrNull;
        if (task != null &&
            (lower.contains(task.title.toLowerCase()) ||
                lower.contains(task.deadlineLabel.toLowerCase()) ||
                (task.dueDate != null &&
                    lower.contains(
                      indonesianWeekdayName(task.dueDate!.weekday).toLowerCase(),
                    )))) {
          final BrainDumpAction resolved = BrainDumpValidator.validateAction(
            pending.copyWith(
              entityId: task.id,
              title: task.title,
              candidateEntityIds: const <String>[],
              sourceSegment: '${pending.sourceSegment} $answer',
            ),
            existingTasks: existingTasks,
            existingTransactions: existingTransactions,
            now: now,
          );
          return _finalizeResult(
            input: answer,
            actions: <BrainDumpAction>[resolved],
            state: state.copyWith(clearPendingClarification: true),
            now: now,
            usedAi: false,
          );
        }
      }
    }

    return null;
  }

  /// Menangani pertanyaan tugas ("Apa aja tugas ku besok?") dan simulasi/pertanyaan
  /// keuangan ("Kalau aku beli HP 3 juta, sisa uangku berapa?") secara read-only.
  BrainDumpPipelineResult? _tryHandleQuery({
    required String input,
    required BrainDumpConversationState state,
    required List<TaskItem> existingTasks,
    required List<TransactionItem> existingTransactions,
    int? currentBalance,
    required DateTime now,
  }) {
    final String lower = input.toLowerCase();

    // Query keuangan / simulasi saldo
    final FinancialInterpretation fin = FinancialParser.interpret(input);
    if (fin.kind == FinancialKind.query) {
      final int balance =
          currentBalance ??
          existingTransactions.fold<int>(
            0,
            (int sum, TransactionItem t) => sum + t.amount,
          );
      final int? simAmount = fin.parsedAmount?.amount;
      final String msg;
      if (simAmount != null &&
          RegExp(r'\b(?:kalau|kalo|jika|beli|bayar)\b').hasMatch(lower)) {
        final int remaining = balance - simAmount;
        msg = remaining >= 0
            ? 'Kalau kamu mengeluarkan ${formatRupiah(simAmount)}, sisa saldomu dari ${formatRupiahSigned(balance)} menjadi ${formatRupiah(remaining)}. Tidak ada transaksi yang dicatat.'
            : 'Saldo saat ini ${formatRupiahSigned(balance)}, jadi kurang ${formatRupiah(remaining.abs())} untuk pengeluaran ${formatRupiah(simAmount)}. Tidak ada transaksi yang dicatat.';
      } else {
        final int expense = existingTransactions
            .where((TransactionItem t) => t.amount < 0)
            .fold<int>(0, (int s, TransactionItem t) => s + t.amount.abs());
        msg =
            'Saldo kamu saat ini ${formatRupiahSigned(balance)} dengan total pengeluaran tercatat ${formatRupiah(expense)}.';
      }
      final BrainDumpAction queryAction = BrainDumpAction(
        actionId: newDocumentId(),
        intent: BrainDumpIntent.query,
        actionType: BrainDumpActionType.queryFinance,
        entityType: 'query',
        amount: simAmount,
        sourceSegment: input,
      );
      return BrainDumpPipelineResult(
        actions: <BrainDumpAction>[queryAction],
        draftItems: const <BrainDumpItem>[],
        assistantMessage: msg,
        nextState: _recordTurn(state, input, msg, now),
      );
    }

    // Query daftar tugas ("Apa aja tugas ku besok?", "Besok ada tugas gak ya?")
    // Jangan salah deteksi header input list ("Daftar tugas:\n1. ...") atau
    // kata kerja "daftar lomba / daftar ulang" sebagai query.
    final bool isStructuredListInput =
        input.contains('\n') ||
        RegExp(r':\s*\S').hasMatch(input) ||
        RegExp(r'(?:^|\n)\s*(?:\d+[.)]|[-*])\s+').hasMatch(input);
    final bool hasTaskQueryNoun = RegExp(
      r'\b(?:tugas|tgs|deadline|jadwal|rapat|ujian)\b',
    ).hasMatch(lower);
    final bool isTaskQuestion =
        !isStructuredListInput &&
        hasTaskQueryNoun &&
        (RegExp(
              r'\b(?:apa\s+aja|apa\s+saja|cek|lihat|tampilkan|cari|ada\s+tugas\s+(?:gak|ga|nggak|tidak|apa))\b',
            ).hasMatch(lower) ||
            RegExp(
              r'^(?:daftar|list)\s+(?:tugas|jadwal|deadline)\b',
            ).hasMatch(lower) ||
            lower.contains('?'));
    if (isTaskQuestion) {
      final TemporalResolution temporal = TemporalResolver.resolve(
        input,
        now: now,
        context: TemporalContext.task,
      );
      final List<TaskItem> active = existingTasks
          .where((TaskItem t) => !t.done)
          .toList();
      final List<TaskItem> matched = temporal.date == null
          ? active
          : active.where((TaskItem t) {
              if (t.dueDate == null) return false;
              return t.dueDate!.year == temporal.date!.year &&
                  t.dueDate!.month == temporal.date!.month &&
                  t.dueDate!.day == temporal.date!.day;
            }).toList();

      final String msg = matched.isEmpty
          ? (temporal.rawExpression != null
                ? 'Tidak ada tugas aktif untuk ${temporal.rawExpression}.'
                : 'Saat ini tidak ada tugas aktif.')
          : 'Ada ${matched.length} tugas${temporal.rawExpression != null ? ' untuk ${temporal.rawExpression}' : ''}: '
                '${matched.take(5).map((TaskItem t) => t.title).join(', ')}.';

      final BrainDumpAction queryAction = BrainDumpAction(
        actionId: newDocumentId(),
        intent: BrainDumpIntent.query,
        actionType: BrainDumpActionType.queryTasks,
        entityType: 'query',
        resolvedDate: temporal.isoDate,
        sourceSegment: input,
      );
      return BrainDumpPipelineResult(
        actions: <BrainDumpAction>[queryAction],
        draftItems: const <BrainDumpItem>[],
        assistantMessage: msg,
        nextState: _recordTurn(state, input, msg, now),
      );
    }

    return null;
  }

  bool _isGlobalNegation(String input) {
    final String lower = input.toLowerCase().trim();
    return RegExp(
      r'^(?:jangan\s+(?:buat|bikin|catat|tambah|masukkan)|eh\s+(?:gak|ga|nggak|tidak)\s+jadi|(?:gak|ga|nggak|tidak)\s+jadi\s+(?:beli|buat|catat|bayar)|(?:batal(?:kan)?|cancel)(?:\s+aja)?)\b',
    ).hasMatch(lower);
  }

  /// Menangani percakapan lanjutan terhadap entitas terakhir atau data yang ada:
  /// - "Jam 8 malam aja" -> update waktu tugas terakhir
  /// - "Pindahin ke Rabu" / "Tugas grafkom tadi pindahin ke Rabu" -> update tanggal
  /// - "Yang grafkom udah siap" -> complete task
  /// - "Hapus aja" / "Hapus tugas grafkom" -> delete task (dengan konfirmasi)
  /// - "Eh yang bensin tadi 35rb, bukan 30rb" -> update nominal transaksi
  BrainDumpPipelineResult? _tryHandleFollowUpOrMutation({
    required String input,
    required BrainDumpConversationState state,
    required List<TaskItem> existingTasks,
    required List<TransactionItem> existingTransactions,
    required DateTime now,
  }) {
    final String lower = input.toLowerCase();
    final ReferencedEntity? last = state.lastReferencedEntity;

    // A. Koreksi nominal transaksi ("Eh yang bensin tadi 35rb, bukan 30rb")
    final FinancialInterpretation fin = FinancialParser.interpret(input);
    if (fin.kind == FinancialKind.correction) {
      final int? newAmount = fin.parsedAmount?.amount;
      final String? targetId =
          (last != null &&
              last.entityType == 'transaction' &&
              lower.contains(last.title.toLowerCase()))
          ? last.id
          : null;
      final BrainDumpAction raw = BrainDumpAction(
        actionId: newDocumentId(),
        intent: BrainDumpIntent.update,
        actionType: BrainDumpActionType.updateTransaction,
        entityType: 'transaction',
        entityId: targetId,
        title: input,
        amount: newAmount,
        sourceSegment: input,
      );
      final BrainDumpAction validated = BrainDumpValidator.validateAction(
        raw,
        existingTasks: existingTasks,
        existingTransactions: existingTransactions,
        now: now,
      );
      return _finalizeResult(
        input: input,
        actions: <BrainDumpAction>[validated],
        state: state,
        now: now,
        usedAi: false,
      );
    }

    // B. Tandai tugas selesai ("Yang grafkom udah siap", "Tugas grafkom sudah selesai")
    if (RegExp(
      r'\b(?:udah|sudah|dah)\s+(?:siap|selesai|beres|kelar|done|dikumpul(?:in|kan)?)\b|\btandai\s+selesai\b',
    ).hasMatch(lower)) {
      final bool refersToLast =
          last != null &&
          last.entityType == 'task' &&
          RegExp(r'\b(?:tadi|itu|terakhir)\b').hasMatch(lower);
      final BrainDumpAction raw = BrainDumpAction(
        actionId: newDocumentId(),
        intent: BrainDumpIntent.complete,
        actionType: BrainDumpActionType.completeTask,
        entityType: 'task',
        entityId: refersToLast ? last.id : null,
        title: refersToLast ? last.title : input,
        sourceSegment: input,
      );
      final BrainDumpAction validated = BrainDumpValidator.validateAction(
        raw,
        existingTasks: existingTasks,
        existingTransactions: existingTransactions,
        now: now,
      );
      return _finalizeResult(
        input: input,
        actions: <BrainDumpAction>[validated],
        state: state,
        now: now,
        usedAi: false,
      );
    }

    // C. Hapus tugas ("Hapus aja", "Hapus tugas grafkom")
    if (RegExp(r'\b(?:hapus|delete|buang)\b').hasMatch(lower)) {
      final bool refersToLast =
          last != null &&
          (RegExp(r'^(?:hapus|delete)(?:\s+aja)?$').hasMatch(lower) ||
              RegExp(r'\b(?:tadi|itu|terakhir)\b').hasMatch(lower));
      final bool isTx =
          (refersToLast && last.entityType == 'transaction') ||
          RegExp(r'\b(?:transaksi|pengeluaran|pemasukan)\b').hasMatch(lower);
      final BrainDumpAction raw = BrainDumpAction(
        actionId: newDocumentId(),
        intent: BrainDumpIntent.delete,
        actionType: isTx
            ? BrainDumpActionType.deleteTransaction
            : BrainDumpActionType.deleteTask,
        entityType: isTx ? 'transaction' : 'task',
        entityId: refersToLast ? last.id : null,
        title: refersToLast ? last.title : input,
        sourceSegment: input,
      );
      final BrainDumpAction validated = BrainDumpValidator.validateAction(
        raw,
        existingTasks: existingTasks,
        existingTransactions: existingTransactions,
        now: now,
      );
      return _finalizeResult(
        input: input,
        actions: <BrainDumpAction>[validated],
        state: state,
        now: now,
        usedAi: false,
      );
    }

    // D. Reschedule / pindah jadwal / atur jam follow-up ("Jam 8 malam aja", "Pindahin ke Rabu")
    final bool isMoveCommand = RegExp(
      r'\b(?:pindah(?:in|kan)?|geser|reschedule|tunda|undur(?:in|kan)?|ubah\s+(?:jadwal|deadline|waktu|jam|tanggal)|ganti\s+(?:jadwal|hari|tanggal|jam))\b',
    ).hasMatch(lower);
    final bool isTimeOnlyFollowUp =
        last != null &&
        last.entityType == 'task' &&
        TemporalResolver.resolve(input, now: now).hasAny &&
        RegExp(
          r'^(?:jam|pukul|pk\.?|setengah|besok|lusa|senin|selasa|rabu|kamis|jum|sabtu|minggu)',
        ).hasMatch(lower) &&
        !RegExp(
          r'\b(?:buat|bikin|tugas|rapat|beli|bayar|makan|jajan|kerjain|kerjakan|belajar)\b',
        ).hasMatch(lower);

    if (isMoveCommand || isTimeOnlyFollowUp) {
      final bool refersToLast =
          last != null &&
          last.entityType == 'task' &&
          (isTimeOnlyFollowUp ||
              RegExp(r'\b(?:tadi|itu|terakhir)\b').hasMatch(lower) ||
              !existingTasks.any(
                (TaskItem t) => lower.contains(t.title.toLowerCase()),
              ));
      final BrainDumpAction raw = BrainDumpAction(
        actionId: newDocumentId(),
        intent: BrainDumpIntent.update,
        actionType: BrainDumpActionType.updateTask,
        entityType: 'task',
        entityId: refersToLast ? last.id : null,
        title: refersToLast ? last.title : input,
        sourceSegment: input,
      );
      final BrainDumpAction validated = BrainDumpValidator.validateAction(
        raw,
        existingTasks: existingTasks,
        existingTransactions: existingTransactions,
        now: now,
      );
      return _finalizeResult(
        input: input,
        actions: <BrainDumpAction>[validated],
        state: state,
        now: now,
        usedAi: false,
      );
    }

    return null;
  }

  List<BrainDumpAction> _actionsFromAiItems(
    List<BrainDumpItem> items,
    String sourceInput,
  ) {
    return items.map((BrainDumpItem item) {
      final bool isFinance = item.isFinance;
      return BrainDumpAction(
        actionId: newDocumentId(),
        intent: BrainDumpIntent.create,
        actionType: isFinance
            ? BrainDumpActionType.createTransaction
            : BrainDumpActionType.createTask,
        entityType: isFinance ? 'transaction' : 'task',
        itemType: item.type,
        title: item.title,
        description: item.description,
        amount: item.amount,
        category: item.category,
        resolvedDate: isFinance ? item.transactionDate : item.dueDate,
        resolvedTime: isFinance ? null : item.dueTime,
        sourceSegment: items.length == 1 ? sourceInput : item.title,
      );
    }).toList();
  }

  /// Parser multi-intent deterministik lokal (digunakan saat offline/test/fallback).
  List<BrainDumpAction> _parseLocally(String input, {required DateTime now}) {
    final List<String> segments = _splitMultiIntentSegments(input);
    final List<BrainDumpAction> results = <BrainDumpAction>[];
    String? inheritedDate;
    bool inheritedPastContext = false;
    DateTime? previousTaskDate;
    DateTime? previousTxDate;

    for (final String seg in segments) {
      final String segment = seg.trim();
      if (segment.isEmpty) continue;
      final String lower = segment.toLowerCase();

      // Cek apakah segmen ini diawali kata tanggal kelompok (mis. "Kemarin makan 20rb, parkir 2rb")
      final TemporalResolution segTemporal = TemporalResolver.resolve(
        segment,
        now: now,
        context: TemporalContext.transaction,
      );
      final bool isPreviousDayChain = RegExp(
        r'\b(?:kemarin\s*nya(?:\s+lagi)?|kemaren\s*nya(?:\s+lagi)?)\b',
      ).hasMatch(lower);
      String? txDateIso = segTemporal.isoDate;
      if (isPreviousDayChain && previousTxDate != null) {
        final DateTime prevDay = previousTxDate.subtract(
          const Duration(days: 1),
        );
        txDateIso =
            '${prevDay.year.toString().padLeft(4, '0')}-'
            '${prevDay.month.toString().padLeft(2, '0')}-'
            '${prevDay.day.toString().padLeft(2, '0')}';
      }
      if (txDateIso != null &&
          RegExp(r'\b(?:kemarin|kemaren|kmrn|lalu|tadi)\b').hasMatch(lower)) {
        inheritedDate = txDateIso;
        inheritedPastContext = true;
      }

      // Lewati negasi atau basa-basi pengantar murni ("Oke jadi gini", "Eh iya", "Halo")
      if (_isGlobalNegation(segment)) continue;
      if (RegExp(
        r'^(?:(?:oke|ok|jadi|gini|begini|eh|oh|iya|ya|halo|hai|hi|bro|min|tolong|coba|misalnya|misal|nah|nih|btw)\s*)+$',
        caseSensitive: false,
      ).hasMatch(segment.replaceAll(RegExp(r'[,.:;!?]+'), ' ').trim())) {
        continue;
      }

      final FinancialInterpretation fin = FinancialParser.interpret(segment);
      if (fin.kind == FinancialKind.expense ||
          fin.kind == FinancialKind.income ||
          fin.kind == FinancialKind.refund ||
          fin.kind == FinancialKind.debtPayment) {
        final bool isIncome =
            fin.kind == FinancialKind.income || fin.kind == FinancialKind.refund;
        final String? resolvedTxDate =
            txDateIso ?? (inheritedPastContext ? inheritedDate : null);
        if (resolvedTxDate != null) {
          previousTxDate = DateTime.tryParse(resolvedTxDate) ?? previousTxDate;
        }
        results.add(
          BrainDumpAction(
            actionId: newDocumentId(),
            intent: BrainDumpIntent.create,
            actionType: BrainDumpActionType.createTransaction,
            entityType: 'transaction',
            itemType: isIncome
                ? BrainDumpItemType.income
                : BrainDumpItemType.expense,
            title: segment,
            amount: fin.parsedAmount?.amount,
            isApproximateAmount: fin.parsedAmount?.isApproximate ?? false,
            category: fin.suggestedCategory,
            resolvedDate: resolvedTxDate,
            sourceSegment: segment,
          ),
        );
        continue;
      }

      if (fin.kind == FinancialKind.internalTransfer ||
          fin.kind == FinancialKind.debt ||
          fin.kind == FinancialKind.receivable) {
        results.add(
          BrainDumpAction(
            actionId: newDocumentId(),
            intent: BrainDumpIntent.noop,
            actionType: BrainDumpActionType.unsupported,
            entityType: 'none',
            status: BrainDumpActionStatus.unsupported,
            clarificationQuestion: fin.reason,
            sourceSegment: segment,
          ),
        );
        continue;
      }

      // Rencana pembelian atau tugas / jadwal (dukung rantai "besoknya lagi" & "siangnya/sorenya/malamnya")
      final TemporalResolution taskTemp = TemporalResolver.resolve(
        segment,
        now: now,
        context: TemporalContext.task,
      );
      String? taskDateIso = taskTemp.isoDate;
      final bool isNextDayChain = RegExp(
        r'\b(?:besok\s*nya(?:\s+lagi)?|bsk\s*nya(?:\s+lagi)?|keesokan\s+harinya|hari\s+berikutnya)\b',
      ).hasMatch(lower);
      final bool isSameDayPeriodChain = RegExp(
        r'\b(?:paginya|siangnya|sorenya|malamnya|malemnya)\b',
      ).hasMatch(lower);
      if (isNextDayChain && previousTaskDate != null) {
        final DateTime nextDay = previousTaskDate.add(const Duration(days: 1));
        taskDateIso =
            '${nextDay.year.toString().padLeft(4, '0')}-'
            '${nextDay.month.toString().padLeft(2, '0')}-'
            '${nextDay.day.toString().padLeft(2, '0')}';
      } else if (isSameDayPeriodChain &&
          taskDateIso == null &&
          previousTaskDate != null) {
        taskDateIso =
            '${previousTaskDate.year.toString().padLeft(4, '0')}-'
            '${previousTaskDate.month.toString().padLeft(2, '0')}-'
            '${previousTaskDate.day.toString().padLeft(2, '0')}';
      }
      if (taskDateIso != null) {
        previousTaskDate = DateTime.tryParse(taskDateIso) ?? previousTaskDate;
      }

      final bool isSchedule = RegExp(
        r'\b(?:rapat|meeting|kelas|kuliah|janji|pertemuan|seminar|presentasi)\b',
      ).hasMatch(lower);
      results.add(
        BrainDumpAction(
          actionId: newDocumentId(),
          intent: BrainDumpIntent.create,
          actionType: BrainDumpActionType.createTask,
          entityType: 'task',
          itemType: isSchedule
              ? BrainDumpItemType.schedule
              : BrainDumpItemType.task,
          title: segment,
          resolvedDate: taskDateIso,
          resolvedTime: taskTemp.hhmm,
          recurrence: taskTemp.recurrence,
          sourceSegment: segment,
        ),
      );
    }

    return results;
  }

  /// Memecah kalimat multi-intent tanpa memotong angka desimal ("1,5 juta"),
  /// kalimat bersyarat ("Kalau dosen masuk besok, ingetin aku bawa laptop"),
  /// maupun frasa koreksi ("Senin, eh Selasa aja deh").
  List<String> _splitMultiIntentSegments(String text) {
    // Jangan pecah frasa koreksi singkat ("Senin, eh Selasa aja deh"),
    // tetapi TETAP pecah jika ada beberapa klausa ("makan 18rb, eh gak jadi beli boba 22rb, terus besok...").
    final bool isShortSelfCorrection =
        RegExp(r',\s*(?:eh|ralat|bukan)\b', caseSensitive: false)
            .hasMatch(text) &&
        !RegExp(
          r'\b(?:gak\s+jadi|ga\s+jadi|nggak\s+jadi|tidak\s+jadi|batal|terus|trus|kemudian)\b',
          caseSensitive: false,
        ).hasMatch(text);
    if (isShortSelfCorrection) {
      return <String>[text.trim()];
    }
    if (RegExp(r'^\s*(?:kalau|kalo|jika)\b', caseSensitive: false)
        .hasMatch(text)) {
      return <String>[text.trim()];
    }
    final List<String> raw = text
        .split(
          RegExp(
            r'[;\n]+|(?<!\d)[.!?]\s+|(?<!\d),\s*(?:(?:sama|dan|terus|trus|trs|lalu|serta)\s+)?|'
            r'\b(?:(?:dan|lalu|serta)\s+)?(?:terus|trus|trs|kemudian|selanjutnya|habis\s+itu|habis\s+tu|abis\s+itu|abis\s+tu|setelah\s+itu|sekalian)\b\s+|'
            r'\b(?:dan|serta|sama)\s+(?=(?:(?:aku|saya|gue|gw|ku)\s+)?(?:(?:udah|sudah|dah|mau|lagi|baru|tadi)\s+)?(?:revisi|kirim|belajar|hubungi|beli|membeli|bayar|membayar|jajan|makan|minum|kopi|nasi|teh|ayam|bakso|mie|parkir|bensin|belanja|transfer|dapat|dapet|gaji|kumpul|kumpulkan|kerjain|kerjakan|tugas|quiz|kuis|rapat|meeting|ingetin|ingatkan|besok|lusa|hari\s+ini|malam\s+ini|nanti)\b)',
            caseSensitive: false,
          ),
        )
        .map(
          (String s) => s
              .replaceFirst(RegExp(r'^\s*(?:[-*•]\s*|\d+[.)]\s+)'), '')
              .trim(),
        )
        .where((String s) => s.isNotEmpty)
        .toList();

    // Gabungkan kembali segmen awalan yang HANYA berisi keterangan waktu
    // (mis. "Besok, aku ada UAS" atau "Besok jam 8, aku ada UAS sampai jam 10")
    // agar tidak menjadi item kosong/hantu tersendiri.
    final List<String> merged = <String>[];
    for (int i = 0; i < raw.length; i++) {
      final String cur = raw[i];
      if (i + 1 < raw.length && _isPureTemporalSegment(cur)) {
        raw[i + 1] = '$cur ${raw[i + 1]}';
        continue;
      }
      merged.add(cur);
    }
    return merged;
  }

  bool _isPureTemporalSegment(String segment) {
    final String stripped = segment
        .replaceAll(
          RegExp(
            r"\b(?:hari\s+)?(?:senin|selasa|rabu|kamis|jum'?at|sabtu|minggu|ahad)(?:\s+(?:depan|besok|ini|kemarin|kmrn|lalu))?\b",
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'\b(?:hari\s+ini|besok\s*nya(?:\s+lagi)?|besok|bsk|lusa|kemarin|kmrn|tadi|nanti|pagi|siang|sore|malam|malem|minggu\s+depan|akhir\s+pekan)\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'\b(?:dari\s+)?(?:jam|pukul|pk\.?)\s*\d{1,2}(?:[:.]\d{2})?(?:\s*(?:sampai(?:\s+dengan)?|s\.?d\.?|s/d|hingga|-|–)\s*(?:(?:jam|pukul|pk\.?)\s*)?\d{1,2}(?:[:.]\d{2})?)?\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r"\b(?:(?:habis|abis|setelah|sebelum|ba'?da)\s+)?(?:subuh|dzuhur|zuhur|dhuhur|ashar|asar|maghrib|magrib|isya|isa)\b",
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '')
        .trim();
    return stripped.isEmpty;
  }

  /// Melengkapi item yang terlewat oleh model ringan pada kalimat multi-item
  /// (mis. model hanya menangkap 50k dan melewatkan 32000 di klausa kedua).
  List<BrainDumpAction> _mergeMissingLocalActions({
    required List<BrainDumpAction> aiActions,
    required String input,
    required DateTime now,
  }) {
    final List<String> segments = _splitMultiIntentSegments(input);
    if (segments.length <= aiActions.length) {
      return aiActions;
    }

    final List<BrainDumpAction> localActions = _parseLocally(input, now: now);
    if (localActions.length <= aiActions.length) {
      return aiActions;
    }

    final List<BrainDumpAction> merged = List<BrainDumpAction>.of(aiActions);
    for (final BrainDumpAction loc in localActions) {
      if (!loc.isReady) continue;
      if (loc.entityType == 'transaction' &&
          (loc.amount == null || loc.amount! <= 0)) {
        continue;
      }

      final bool alreadyCovered = merged.any(
        (BrainDumpAction existing) => _actionsOverlap(existing, loc),
      );
      if (!alreadyCovered) {
        merged.add(loc);
      }
    }
    return merged;
  }

  bool _actionsOverlap(BrainDumpAction a, BrainDumpAction b) {
    if (a.entityType != b.entityType) return false;
    final bool isTask = a.entityType == 'task';
    final String cleanA = BrainDumpValidator.cleanTitle(
      a.title,
      isTask: isTask,
    ).toLowerCase();
    final String cleanB = BrainDumpValidator.cleanTitle(
      b.title,
      isTask: isTask,
    ).toLowerCase();

    if (!isTask) {
      if (a.amount != null && b.amount != null) {
        if (a.amount == b.amount) return true;
        return cleanA == cleanB;
      }
    }
    if (cleanA == cleanB) return true;
    final Set<String> tokensA = _meaningfulTokens(cleanA);
    final Set<String> tokensB = _meaningfulTokens(cleanB);
    return tokensA.intersection(tokensB).isNotEmpty;
  }

  Set<String> _meaningfulTokens(String text) {
    const Set<String> stop = <String>{
      'dan',
      'yang',
      'untuk',
      'dari',
      'beli',
      'membeli',
      'bayar',
      'tugas',
      'pengeluaran',
      'pemasukan',
    };
    return text
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((String w) => w.length >= 3 && !stop.contains(w))
        .toSet();
  }

  BrainDumpPipelineResult _finalizeResult({
    required String input,
    required List<BrainDumpAction> actions,
    required BrainDumpConversationState state,
    required DateTime now,
    required bool usedAi,
    List<String> warnings = const <String>[],
  }) {
    final List<BrainDumpItem> drafts = actions
        .where((BrainDumpAction a) => a.isReady)
        .map((BrainDumpAction a) => a.toBrainDumpItem())
        .whereType<BrainDumpItem>()
        .toList();

    final BrainDumpAction? pending = actions
        .where(
          (BrainDumpAction a) => a.needsClarification || a.needsConfirmation,
        )
        .firstOrNull;

    final String message = _buildAssistantMessage(actions, pending);

    // Simpan entitas baru/terkait ke memori percakapan
    final List<ReferencedEntity> nextEntities = List<ReferencedEntity>.of(
      state.recentEntities,
    );
    for (final BrainDumpAction a in actions.where((a) => a.isReady)) {
      if (a.entityType == 'task' || a.entityType == 'transaction') {
        nextEntities.add(
          ReferencedEntity(
            entityType: a.entityType,
            id: a.entityId ?? a.actionId,
            title: a.title,
            date: a.resolvedDate,
            time: a.resolvedTime,
            amount: a.amount,
            category: a.category,
          ),
        );
      }
    }

    final BrainDumpConversationState nextState = _recordTurn(
      state.copyWith(
        recentEntities: nextEntities,
        lastSuccessfulAction: actions.where((a) => a.isReady).lastOrNull,
        pendingClarification: pending,
        clearPendingClarification: pending == null,
      ),
      input,
      message,
      now,
    );

    return BrainDumpPipelineResult(
      actions: actions,
      draftItems: drafts,
      assistantMessage: message,
      clarificationQuestion: pending?.clarificationQuestion,
      pendingClarification: pending,
      nextState: nextState,
      usedAi: usedAi,
      warnings: warnings,
    );
  }

  String _buildAssistantMessage(
    List<BrainDumpAction> actions,
    BrainDumpAction? pending,
  ) {
    if (actions.isEmpty) {
      return 'Tidak ada transaksi, tugas, atau jadwal yang terdeteksi.';
    }
    final List<String> parts = <String>[];
    for (final BrainDumpAction a in actions) {
      if (a.status == BrainDumpActionStatus.unsupported) {
        parts.add(
          a.clarificationQuestion ??
              'Tindakan tersebut belum didukung oleh aplikasi saat ini.',
        );
        continue;
      }
      if (a.needsClarification || a.needsConfirmation) {
        continue;
      }
      switch (a.actionType) {
        case BrainDumpActionType.createTransaction:
          final bool income = a.itemType == BrainDumpItemType.income;
          final String approxNote = a.isApproximateAmount ? ' (perkiraan)' : '';
          parts.add(
            'Siap mencatat ${income ? 'pemasukan' : 'pengeluaran'} "${a.title}" '
            '${formatRupiah(a.amount ?? 0)}$approxNote'
            '${a.resolvedDate != null ? ' (${a.resolvedDate})' : ''}.',
          );
        case BrainDumpActionType.createTask:
          parts.add(
            'Siap membuat tugas "${a.title}"'
            '${a.resolvedDate != null ? ' untuk ${a.resolvedDate}' : ''}'
            '${a.resolvedTime != null ? ' pukul ${a.resolvedTime}' : ''}.',
          );
        case BrainDumpActionType.updateTask:
          parts.add(
            'Siap memperbarui jadwal "${a.title}"'
            '${a.resolvedDate != null ? ' ke ${a.resolvedDate}' : ''}'
            '${a.resolvedTime != null ? ' pukul ${a.resolvedTime}' : ''}.',
          );
        case BrainDumpActionType.completeTask:
          parts.add('Tugas "${a.title}" ditandai selesai.');
        case BrainDumpActionType.deleteTask:
          parts.add('Tugas "${a.title}" siap dihapus.');
        case BrainDumpActionType.updateTransaction:
          parts.add(
            'Siap memperbarui transaksi "${a.title}"'
            '${a.amount != null ? ' menjadi ${formatRupiah(a.amount!)}' : ''}.',
          );
        case BrainDumpActionType.deleteTransaction:
          parts.add('Transaksi "${a.title}" siap dihapus.');
        case BrainDumpActionType.queryTasks:
        case BrainDumpActionType.queryFinance:
        case BrainDumpActionType.clarify:
        case BrainDumpActionType.unsupported:
          break;
      }
    }

    if (pending?.clarificationQuestion != null) {
      parts.add(pending!.clarificationQuestion!);
    }

    return parts.isEmpty
        ? 'Periksa draf yang disiapkan sebelum menyimpan.'
        : parts.join(' ');
  }

  BrainDumpConversationState _recordTurn(
    BrainDumpConversationState state,
    String userText,
    String assistantText,
    DateTime now,
  ) {
    return state.copyWith(
      history: <ConversationTurn>[
        ...state.history,
        ConversationTurn(role: 'user', text: userText, timestamp: now),
        ConversationTurn(role: 'assistant', text: assistantText, timestamp: now),
      ],
    );
  }
}
