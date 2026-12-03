import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';

enum DataExportFormat {
  transactionsCsv,
  tasksCsv,
  jsonBackup,
  zipAll;

  String get title => switch (this) {
    DataExportFormat.transactionsCsv => 'Transaksi Keuangan (CSV)',
    DataExportFormat.tasksCsv => 'Daftar Tugas (CSV)',
    DataExportFormat.jsonBackup => 'Backup Lengkap (JSON)',
    DataExportFormat.zipAll => 'Semua File Sekaligus (ZIP)',
  };

  String get subtitle => switch (this) {
    DataExportFormat.transactionsCsv =>
      'Bisa langsung dibuka di Excel atau Google Sheets.',
    DataExportFormat.tasksCsv =>
      'Bisa langsung dibuka di Excel atau Google Sheets.',
    DataExportFormat.jsonBackup =>
      'Seluruh profil, tugas, dan transaksi dalam 1 file.',
    DataExportFormat.zipAll =>
      'Paket 1 file berisi JSON + CSV Transaksi + CSV Tugas.',
  };

  String get mimeType => switch (this) {
    DataExportFormat.transactionsCsv || DataExportFormat.tasksCsv => 'text/csv',
    DataExportFormat.jsonBackup => 'application/json',
    DataExportFormat.zipAll => 'application/zip',
  };
}

enum DataExportAction { saveToDevice, share }

class DataExportResult {
  final List<File> files;
  final String folderPath;
  final bool shared;
  final DataExportFormat format;
  final DataExportAction action;

  /// Lokasi yang ramah dibaca pengguna (mis. `Download/AturAja/aturaja_...`).
  final String? savedLocation;

  String get primaryFileName =>
      files.isNotEmpty ? files.first.uri.pathSegments.last : '';

  const DataExportResult({
    required this.files,
    required this.folderPath,
    required this.shared,
    this.format = DataExportFormat.zipAll,
    this.action = DataExportAction.share,
    this.savedLocation,
  });
}

/// Membuat salinan data pengguna dalam format CSV, JSON, atau paket ZIP,
/// lalu menyimpannya ke folder Download perangkat atau membagikannya sebagai
/// satu file tunggal agar kompatibel dengan WhatsApp, Telegram, Gmail, dan
/// Google Drive. Data sensitif seperti token, password, dan path internal foto
/// struk tidak disertakan.
class DataExportService {
  static const MethodChannel _downloadsChannel = MethodChannel(
    'com.aturaja.app/downloads',
  );

  /// Mengekspor satu file sesuai [format], lalu menjalankan [action]
  /// (simpan ke perangkat atau bagikan lewat share sheet).
  Future<DataExportResult> export({
    required List<TaskItem> tasks,
    required List<TransactionItem> transactions,
    required ProfileData profile,
    required DataExportFormat format,
    required DataExportAction action,
  }) async {
    final String timestamp = _timestamp(DateTime.now());
    final String prefix = 'aturaja_export_$timestamp';
    final _GeneratedExport generated = _buildExportPayload(
      prefix: prefix,
      format: format,
      tasks: tasks,
      transactions: transactions,
      profile: profile,
    );

    if (action == DataExportAction.saveToDevice) {
      return _saveGeneratedFile(generated: generated, format: format);
    }

    final Directory directory = await _exportDirectory();
    final File file = File('${directory.path}/${generated.fileName}');
    await file.writeAsBytes(generated.bytes, flush: true);

    bool shared = false;
    try {
      // Jangan kirim `text` bersamaan dengan `files` dan gunakan 1 file
      // tunggal dengan MIME type spesifik agar WhatsApp/Telegram tidak
      // membuang lampiran dan aplikasi tidak relevan (mis. YouTube) tidak
      // muncul di share sheet.
      await SharePlus.instance.share(
        ShareParams(
          subject: 'Ekspor ${format.title} - AturAja',
          files: <XFile>[XFile(file.path, mimeType: format.mimeType)],
        ),
      );
      shared = true;
    } catch (error) {
      debugPrint('Share sheet tidak tersedia: $error');
    }

    return DataExportResult(
      files: <File>[file],
      folderPath: directory.path,
      shared: shared,
      format: format,
      action: action,
    );
  }

  /// Kompatibilitas mundur: membuat 3 file mentah (JSON + 2 CSV) lalu
  /// membagikan paket ZIP-nya sebagai 1 file tunggal.
  Future<DataExportResult> exportAndShare({
    required List<TaskItem> tasks,
    required List<TransactionItem> transactions,
    required ProfileData profile,
  }) async {
    final Directory directory = await _exportDirectory();
    final String timestamp = _timestamp(DateTime.now());
    final String prefix = 'aturaja_export_$timestamp';

    final File jsonFile = File('${directory.path}/$prefix.json');
    final File tasksCsv = File('${directory.path}/${prefix}_tasks.csv');
    final File transactionsCsv = File(
      '${directory.path}/${prefix}_transactions.csv',
    );

    final String jsonContent = _jsonPayload(
      tasks: tasks,
      transactions: transactions,
      profile: profile,
    );
    final String tasksCsvContent = _tasksCsv(tasks);
    final String transactionsCsvContent = _transactionsCsv(transactions);

    await jsonFile.writeAsString(jsonContent, flush: true);
    await tasksCsv.writeAsString(tasksCsvContent, flush: true);
    await transactionsCsv.writeAsString(transactionsCsvContent, flush: true);

    final File zipFile = File('${directory.path}/$prefix.zip');
    await zipFile.writeAsBytes(
      _encodeZip(
        prefix: prefix,
        jsonContent: jsonContent,
        tasksCsvContent: tasksCsvContent,
        transactionsCsvContent: transactionsCsvContent,
      ),
      flush: true,
    );

    final List<File> files = <File>[jsonFile, tasksCsv, transactionsCsv];
    bool shared = false;
    try {
      await SharePlus.instance.share(
        ShareParams(
          subject: 'Ekspor data AturAja',
          files: <XFile>[
            XFile(zipFile.path, mimeType: DataExportFormat.zipAll.mimeType),
          ],
        ),
      );
      shared = true;
    } catch (error) {
      debugPrint('Share sheet tidak tersedia: $error');
    }

    return DataExportResult(
      files: files,
      folderPath: directory.path,
      shared: shared,
      format: DataExportFormat.zipAll,
      action: DataExportAction.share,
    );
  }

  Future<DataExportResult> _saveGeneratedFile({
    required _GeneratedExport generated,
    required DataExportFormat format,
  }) async {
    if (Platform.isAndroid) {
      try {
        final String? savedLocation = await _downloadsChannel
            .invokeMethod<String>('saveToDownloads', <String, dynamic>{
              'fileName': generated.fileName,
              'mimeType': format.mimeType,
              'bytes': Uint8List.fromList(generated.bytes),
            });
        if (savedLocation != null && savedLocation.isNotEmpty) {
          return DataExportResult(
            files: const <File>[],
            folderPath: savedLocation,
            shared: false,
            format: format,
            action: DataExportAction.saveToDevice,
            savedLocation: savedLocation,
          );
        }
      } catch (error) {
        debugPrint('Channel Download Android tidak tersedia: $error');
      }
    }

    final Directory directory = await _persistentSaveDirectory();
    final File file = File('${directory.path}/${generated.fileName}');
    await file.writeAsBytes(generated.bytes, flush: true);

    return DataExportResult(
      files: <File>[file],
      folderPath: directory.path,
      shared: false,
      format: format,
      action: DataExportAction.saveToDevice,
      savedLocation: file.path,
    );
  }

  _GeneratedExport _buildExportPayload({
    required String prefix,
    required DataExportFormat format,
    required List<TaskItem> tasks,
    required List<TransactionItem> transactions,
    required ProfileData profile,
  }) {
    switch (format) {
      case DataExportFormat.transactionsCsv:
        return _GeneratedExport(
          fileName: '${prefix}_transactions.csv',
          bytes: utf8.encode(_transactionsCsv(transactions)),
        );
      case DataExportFormat.tasksCsv:
        return _GeneratedExport(
          fileName: '${prefix}_tasks.csv',
          bytes: utf8.encode(_tasksCsv(tasks)),
        );
      case DataExportFormat.jsonBackup:
        return _GeneratedExport(
          fileName: '$prefix.json',
          bytes: utf8.encode(
            _jsonPayload(
              tasks: tasks,
              transactions: transactions,
              profile: profile,
            ),
          ),
        );
      case DataExportFormat.zipAll:
        return _GeneratedExport(
          fileName: '$prefix.zip',
          bytes: _encodeZip(
            prefix: prefix,
            jsonContent: _jsonPayload(
              tasks: tasks,
              transactions: transactions,
              profile: profile,
            ),
            tasksCsvContent: _tasksCsv(tasks),
            transactionsCsvContent: _transactionsCsv(transactions),
          ),
        );
    }
  }

  static List<int> _encodeZip({
    required String prefix,
    required String jsonContent,
    required String tasksCsvContent,
    required String transactionsCsvContent,
  }) {
    final Archive archive = Archive()
      ..addFile(ArchiveFile.bytes('$prefix.json', utf8.encode(jsonContent)))
      ..addFile(
        ArchiveFile.bytes(
          '${prefix}_tasks.csv',
          utf8.encode(tasksCsvContent),
        ),
      )
      ..addFile(
        ArchiveFile.bytes(
          '${prefix}_transactions.csv',
          utf8.encode(transactionsCsvContent),
        ),
      );
    return ZipEncoder().encode(archive);
  }

  static String _jsonPayload({
    required List<TaskItem> tasks,
    required List<TransactionItem> transactions,
    required ProfileData profile,
  }) {
    return const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      'exported_at': DateTime.now().toIso8601String(),
      'profile': profile.toJson(),
      'tasks': tasks.map(_taskJson).toList(),
      'transactions': transactions.map(_transactionJson).toList(),
    });
  }

  Future<Directory> _exportDirectory() async {
    try {
      final Directory directory = await getTemporaryDirectory();
      return Directory(
        '${directory.path}${Platform.pathSeparator}aturaja_exports',
      )..createSync(recursive: true);
    } catch (error) {
      debugPrint('Direktori sementara tidak tersedia: $error');
      return Directory.systemTemp.createTempSync('aturaja_exports_');
    }
  }

  Future<Directory> _persistentSaveDirectory() async {
    try {
      final Directory? downloads = await getDownloadsDirectory();
      if (downloads != null) {
        return Directory(
          '${downloads.path}${Platform.pathSeparator}AturAja',
        )..createSync(recursive: true);
      }
    } catch (_) {
      // Lanjut ke direktori dokumen aplikasi.
    }
    try {
      final Directory docs = await getApplicationDocumentsDirectory();
      return Directory(
        '${docs.path}${Platform.pathSeparator}AturAja_Exports',
      )..createSync(recursive: true);
    } catch (error) {
      debugPrint('Direktori penyimpanan lokal tidak tersedia: $error');
      return _exportDirectory();
    }
  }

  static Map<String, dynamic> _taskJson(TaskItem task) => <String, dynamic>{
    'id': task.id,
    'title': task.title,
    'categories': task.categories,
    'description': task.description,
    'deadline': task.deadline,
    'due_date': task.dueDate?.toIso8601String(),
    'done': task.done,
    'created_at': task.createdAt?.toIso8601String(),
    'updated_at': task.updatedAt?.toIso8601String(),
    'completed_at': task.completedAt?.toIso8601String(),
  };

  static Map<String, dynamic> _transactionJson(TransactionItem transaction) =>
      <String, dynamic>{
        'id': transaction.id,
        'label': transaction.label,
        'amount': transaction.amount,
        'category': transaction.cat,
        'time': transaction.time,
        'date': transaction.date,
        'consumtive': transaction.consumtive,
        'has_receipt': transaction.receiptImagePath != null,
        'created_at': transaction.createdAt?.toIso8601String(),
        'updated_at': transaction.updatedAt?.toIso8601String(),
      };

  static String _tasksCsv(List<TaskItem> tasks) {
    final StringBuffer buffer = StringBuffer('\uFEFF');
    buffer.write(
      'id,title,categories,description,deadline,due_date,done,created_at,updated_at,completed_at\r\n',
    );
    for (final TaskItem task in tasks) {
      final String row = <String>[
        task.id,
        task.title,
        task.categories.join('|'),
        task.description,
        task.deadline,
        task.dueDate?.toIso8601String() ?? '',
        task.done ? 'true' : 'false',
        task.createdAt?.toIso8601String() ?? '',
        task.updatedAt?.toIso8601String() ?? '',
        task.completedAt?.toIso8601String() ?? '',
      ].map(_csvCell).join(',');
      buffer.write('$row\r\n');
    }
    return buffer.toString();
  }

  static String _transactionsCsv(List<TransactionItem> transactions) {
    final StringBuffer buffer = StringBuffer('\uFEFF');
    buffer.write(
      'id,label,amount,category,time,date,consumtive,has_receipt,created_at,updated_at\r\n',
    );
    for (final TransactionItem transaction in transactions) {
      final String row = <String>[
        transaction.id,
        transaction.label,
        transaction.amount.toString(),
        transaction.cat,
        transaction.time,
        transaction.date,
        transaction.consumtive ? 'true' : 'false',
        transaction.receiptImagePath != null ? 'true' : 'false',
        transaction.createdAt?.toIso8601String() ?? '',
        transaction.updatedAt?.toIso8601String() ?? '',
      ].map(_csvCell).join(',');
      buffer.write('$row\r\n');
    }
    return buffer.toString();
  }

  static String _csvCell(String value) => '"${value.replaceAll('"', '""')}"';

  static String _timestamp(DateTime value) {
    String two(int number) => number.toString().padLeft(2, '0');
    return '${value.year}${two(value.month)}${two(value.day)}_'
        '${two(value.hour)}${two(value.minute)}${two(value.second)}';
  }
}

class _GeneratedExport {
  final String fileName;
  final List<int> bytes;

  const _GeneratedExport({required this.fileName, required this.bytes});
}
