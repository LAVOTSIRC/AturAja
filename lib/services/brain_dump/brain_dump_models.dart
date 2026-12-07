import '../../data/models.dart';
import '../brain_dump_ai_service.dart';

/// Maksud utama dari sebuah pesan pengguna pada AI Brain Dump.
enum BrainDumpIntent {
  create,
  update,
  complete,
  delete,
  query,
  clarify,
  noop;

  static BrainDumpIntent fromValue(Object? value) {
    return switch (value) {
      'create' => BrainDumpIntent.create,
      'update' => BrainDumpIntent.update,
      'complete' => BrainDumpIntent.complete,
      'delete' => BrainDumpIntent.delete,
      'query' => BrainDumpIntent.query,
      'clarify' => BrainDumpIntent.clarify,
      _ => BrainDumpIntent.noop,
    };
  }
}

/// Daftar putih tindakan (allowlist) yang benar-benar didukung oleh AturAja.
enum BrainDumpActionType {
  createTask,
  updateTask,
  completeTask,
  deleteTask,
  createTransaction,
  updateTransaction,
  deleteTransaction,
  queryTasks,
  queryFinance,
  clarify,
  unsupported;

  bool get isMutation =>
      this == createTask ||
      this == updateTask ||
      this == completeTask ||
      this == deleteTask ||
      this == createTransaction ||
      this == updateTransaction ||
      this == deleteTransaction;

  bool get isDestructive => this == deleteTask || this == deleteTransaction;

  static BrainDumpActionType fromValue(Object? value) {
    return switch (value) {
      'create_task' || 'createTask' => BrainDumpActionType.createTask,
      'update_task' || 'updateTask' => BrainDumpActionType.updateTask,
      'complete_task' || 'completeTask' => BrainDumpActionType.completeTask,
      'delete_task' || 'deleteTask' => BrainDumpActionType.deleteTask,
      'create_transaction' ||
      'createTransaction' => BrainDumpActionType.createTransaction,
      'update_transaction' ||
      'updateTransaction' => BrainDumpActionType.updateTransaction,
      'delete_transaction' ||
      'deleteTransaction' => BrainDumpActionType.deleteTransaction,
      'query_tasks' || 'queryTasks' => BrainDumpActionType.queryTasks,
      'query_finance' || 'queryFinance' => BrainDumpActionType.queryFinance,
      'clarify' => BrainDumpActionType.clarify,
      _ => BrainDumpActionType.unsupported,
    };
  }
}

enum BrainDumpActionStatus {
  ready,
  needsClarification,
  needsConfirmation,
  executed,
  rejected,
  unsupported,
}

/// Kontrak tindakan terstruktur hasil analisis AI + validasi deterministik.
class BrainDumpAction {
  final String actionId;
  final BrainDumpIntent intent;
  final BrainDumpActionType actionType;
  final String entityType; // 'task' | 'transaction' | 'query' | 'none'
  final String? entityId;
  final BrainDumpItemType? itemType;
  final String title;
  final String? description;
  final int? amount;
  final bool isApproximateAmount;
  final String currency;
  final String? category;
  final String? rawTemporal;
  final String? resolvedDate; // YYYY-MM-DD
  final String? resolvedTime; // HH:mm
  final String? recurrence;
  final List<String> missingFields;
  final List<String> assumptions;
  final String? ambiguityReason;
  final String? clarificationQuestion;
  final List<String> candidateEntityIds;
  final BrainDumpActionStatus status;
  final String sourceSegment;

  const BrainDumpAction({
    required this.actionId,
    required this.intent,
    required this.actionType,
    required this.entityType,
    this.entityId,
    this.itemType,
    this.title = '',
    this.description,
    this.amount,
    this.isApproximateAmount = false,
    this.currency = 'IDR',
    this.category,
    this.rawTemporal,
    this.resolvedDate,
    this.resolvedTime,
    this.recurrence,
    this.missingFields = const <String>[],
    this.assumptions = const <String>[],
    this.ambiguityReason,
    this.clarificationQuestion,
    this.candidateEntityIds = const <String>[],
    this.status = BrainDumpActionStatus.ready,
    this.sourceSegment = '',
  });

  bool get isReady => status == BrainDumpActionStatus.ready;
  bool get needsClarification =>
      status == BrainDumpActionStatus.needsClarification;
  bool get needsConfirmation =>
      status == BrainDumpActionStatus.needsConfirmation;

  BrainDumpAction copyWith({
    String? actionId,
    BrainDumpIntent? intent,
    BrainDumpActionType? actionType,
    String? entityType,
    String? entityId,
    BrainDumpItemType? itemType,
    String? title,
    String? description,
    bool clearDescription = false,
    int? amount,
    bool clearAmount = false,
    bool? isApproximateAmount,
    String? currency,
    String? category,
    String? rawTemporal,
    String? resolvedDate,
    bool clearResolvedDate = false,
    String? resolvedTime,
    bool clearResolvedTime = false,
    String? recurrence,
    List<String>? missingFields,
    List<String>? assumptions,
    String? ambiguityReason,
    String? clarificationQuestion,
    List<String>? candidateEntityIds,
    BrainDumpActionStatus? status,
    String? sourceSegment,
  }) {
    return BrainDumpAction(
      actionId: actionId ?? this.actionId,
      intent: intent ?? this.intent,
      actionType: actionType ?? this.actionType,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      itemType: itemType ?? this.itemType,
      title: title ?? this.title,
      description: clearDescription ? null : (description ?? this.description),
      amount: clearAmount ? null : (amount ?? this.amount),
      isApproximateAmount: isApproximateAmount ?? this.isApproximateAmount,
      currency: currency ?? this.currency,
      category: category ?? this.category,
      rawTemporal: rawTemporal ?? this.rawTemporal,
      resolvedDate: clearResolvedDate
          ? null
          : (resolvedDate ?? this.resolvedDate),
      resolvedTime: clearResolvedTime
          ? null
          : (resolvedTime ?? this.resolvedTime),
      recurrence: recurrence ?? this.recurrence,
      missingFields: missingFields ?? this.missingFields,
      assumptions: assumptions ?? this.assumptions,
      ambiguityReason: ambiguityReason ?? this.ambiguityReason,
      clarificationQuestion:
          clarificationQuestion ?? this.clarificationQuestion,
      candidateEntityIds: candidateEntityIds ?? this.candidateEntityIds,
      status: status ?? this.status,
      sourceSegment: sourceSegment ?? this.sourceSegment,
    );
  }

  /// Konversi ke [BrainDumpItem] untuk kompatibilitas penuh dengan UI preview.
  BrainDumpItem? toBrainDumpItem() {
    if (actionType == BrainDumpActionType.createTransaction) {
      return BrainDumpItem(
        type: itemType == BrainDumpItemType.income
            ? BrainDumpItemType.income
            : BrainDumpItemType.expense,
        title: title,
        description: description,
        amount: amount,
        category: category,
        transactionDate: resolvedDate,
      );
    }
    if (actionType == BrainDumpActionType.createTask) {
      return BrainDumpItem(
        type: itemType == BrainDumpItemType.schedule
            ? BrainDumpItemType.schedule
            : BrainDumpItemType.task,
        title: title,
        description: description,
        category: category,
        dueDate: resolvedDate,
        dueTime: resolvedTime,
      );
    }
    return null;
  }
}

/// Referensi entitas terakhir dalam percakapan untuk resolusi pronomina
/// ("tadi", "itu", "yang grafkom", "yang bensin").
class ReferencedEntity {
  final String entityType; // 'task' | 'transaction'
  final String id;
  final String title;
  final String? date;
  final String? time;
  final int? amount;
  final String? category;

  const ReferencedEntity({
    required this.entityType,
    required this.id,
    required this.title,
    this.date,
    this.time,
    this.amount,
    this.category,
  });

  factory ReferencedEntity.fromTask(TaskItem task) => ReferencedEntity(
    entityType: 'task',
    id: task.id,
    title: task.title,
    date: task.dueDate?.toIso8601String().split('T').first,
    time: task.dueDate == null
        ? null
        : '${task.dueDate!.hour.toString().padLeft(2, '0')}:'
              '${task.dueDate!.minute.toString().padLeft(2, '0')}',
    category: task.sub,
  );

  factory ReferencedEntity.fromTransaction(TransactionItem tx) =>
      ReferencedEntity(
        entityType: 'transaction',
        id: tx.id,
        title: tx.label,
        date: tx.date,
        time: tx.time,
        amount: tx.amount,
        category: tx.cat,
      );
}

class ConversationTurn {
  final String role; // 'user' | 'assistant'
  final String text;
  final DateTime timestamp;

  const ConversationTurn({
    required this.role,
    required this.text,
    required this.timestamp,
  });
}

/// Memori percakapan terstruktur agar follow-up seperti "Jam 8 malam aja" atau
/// "Pindahin ke Rabu" merujuk tepat ke entitas yang sedang dibahas.
class BrainDumpConversationState {
  static const int maxHistoryTurns = 8;
  static const int maxRecentEntities = 10;

  final List<ConversationTurn> history;
  final List<ReferencedEntity> recentEntities;
  final BrainDumpAction? lastSuccessfulAction;
  final BrainDumpAction? pendingClarification;
  final List<BrainDumpAction> pendingActions;
  final Set<String> executedActionIds;

  const BrainDumpConversationState({
    this.history = const <ConversationTurn>[],
    this.recentEntities = const <ReferencedEntity>[],
    this.lastSuccessfulAction,
    this.pendingClarification,
    this.pendingActions = const <BrainDumpAction>[],
    this.executedActionIds = const <String>{},
  });

  ReferencedEntity? get lastReferencedEntity =>
      recentEntities.isEmpty ? null : recentEntities.last;

  bool hasExecuted(String actionId) => executedActionIds.contains(actionId);

  BrainDumpConversationState copyWith({
    List<ConversationTurn>? history,
    List<ReferencedEntity>? recentEntities,
    BrainDumpAction? lastSuccessfulAction,
    BrainDumpAction? pendingClarification,
    bool clearPendingClarification = false,
    List<BrainDumpAction>? pendingActions,
    Set<String>? executedActionIds,
  }) {
    final List<ConversationTurn> nextHistory = history ?? this.history;
    final List<ReferencedEntity> nextEntities =
        recentEntities ?? this.recentEntities;
    return BrainDumpConversationState(
      history: nextHistory.length > maxHistoryTurns
          ? nextHistory.sublist(nextHistory.length - maxHistoryTurns)
          : nextHistory,
      recentEntities: nextEntities.length > maxRecentEntities
          ? nextEntities.sublist(nextEntities.length - maxRecentEntities)
          : nextEntities,
      lastSuccessfulAction: lastSuccessfulAction ?? this.lastSuccessfulAction,
      pendingClarification: clearPendingClarification
          ? null
          : (pendingClarification ?? this.pendingClarification),
      pendingActions: pendingActions ?? this.pendingActions,
      executedActionIds: executedActionIds ?? this.executedActionIds,
    );
  }
}

/// Hasil akhir pipeline AI Brain Dump yang siap ditampilkan di UI atau diuji.
class BrainDumpPipelineResult {
  final List<BrainDumpAction> actions;
  final List<BrainDumpItem> draftItems;
  final String assistantMessage;
  final String? clarificationQuestion;
  final BrainDumpAction? pendingClarification;
  final BrainDumpConversationState nextState;
  final bool usedAi;
  final bool blockedBySecurity;
  final List<String> warnings;

  const BrainDumpPipelineResult({
    required this.actions,
    required this.draftItems,
    required this.assistantMessage,
    this.clarificationQuestion,
    this.pendingClarification,
    required this.nextState,
    this.usedAi = false,
    this.blockedBySecurity = false,
    this.warnings = const <String>[],
  });

  bool get needsClarification =>
      clarificationQuestion != null && clarificationQuestion!.trim().isNotEmpty;
}
