import 'dart:io';

import 'package:aturaja/data/models.dart';
import 'package:aturaja/services/data_export_service.dart';

/// Ekspor in-memory untuk widget test agar tidak bergantung pada file I/O dan
/// share sheet platform.
class FakeDataExportService extends DataExportService {
  int exportCalls = 0;
  DataExportFormat? lastFormat;
  DataExportAction? lastAction;

  @override
  Future<DataExportResult> export({
    required List<TaskItem> tasks,
    required List<TransactionItem> transactions,
    required ProfileData profile,
    required DataExportFormat format,
    required DataExportAction action,
  }) async {
    exportCalls++;
    lastFormat = format;
    lastAction = action;
    return DataExportResult(
      files: const <File>[],
      folderPath: '/tmp/aturaja_exports',
      shared: false,
      format: format,
      action: action,
      savedLocation: action == DataExportAction.saveToDevice
          ? 'Download/AturAja/aturaja_export.csv'
          : null,
    );
  }

  @override
  Future<DataExportResult> exportAndShare({
    required List<TaskItem> tasks,
    required List<TransactionItem> transactions,
    required ProfileData profile,
  }) async {
    exportCalls++;
    return const DataExportResult(
      files: <File>[],
      folderPath: '/tmp/aturaja_exports',
      shared: false,
    );
  }
}
