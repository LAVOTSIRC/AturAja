import '../utils/task_schedule.dart';

String _stringId(dynamic value) {
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }
  if (value is num) {
    return value.toInt().toString();
  }
  return value?.toString().trim() ?? '';
}

String? _legacyId(dynamic rawId, dynamic rawLegacyId, String id) {
  final String explicit = rawLegacyId is String ? rawLegacyId.trim() : '';
  if (explicit.isNotEmpty) {
    return explicit;
  }
  if (rawId is num) {
    return rawId.toInt().toString();
  }
  return null;
}

DateTime? _dateTime(dynamic value) {
  if (value is DateTime) {
    return value;
  }
  if (value is String) {
    return DateTime.tryParse(value);
  }
  return null;
}

class TransactionItem {
  final String id;
  final String? legacyId;
  final String label;
  final int amount; // negative = expense, positive = income
  final String cat;
  final String time;
  final String date;
  final bool consumtive;
  final String? receiptImagePath;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const TransactionItem({
    required this.id,
    this.legacyId,
    required this.label,
    required this.amount,
    required this.cat,
    required this.time,
    this.date = 'Hari ini',
    this.consumtive = false,
    this.receiptImagePath,
    this.createdAt,
    this.updatedAt,
  });

  TransactionItem copyWith({
    String? id,
    String? legacyId,
    String? label,
    int? amount,
    String? cat,
    String? time,
    String? date,
    bool? consumtive,
    String? receiptImagePath,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool clearReceipt = false,
  }) {
    return TransactionItem(
      id: id ?? this.id,
      legacyId: legacyId ?? this.legacyId,
      label: label ?? this.label,
      amount: amount ?? this.amount,
      cat: cat ?? this.cat,
      time: time ?? this.time,
      date: date ?? this.date,
      consumtive: consumtive ?? this.consumtive,
      receiptImagePath: clearReceipt
          ? null
          : (receiptImagePath ?? this.receiptImagePath),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'legacyId': legacyId,
    'label': label,
    'amount': amount,
    'cat': cat,
    'time': time,
    'date': date,
    'consumtive': consumtive,
    'receiptImagePath': receiptImagePath,
    'createdAt': createdAt?.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory TransactionItem.fromJson(Map<String, dynamic> json) {
    final dynamic rawId = json['id'];
    final String id = _stringId(rawId);
    return TransactionItem(
      id: id,
      legacyId: _legacyId(rawId, json['legacyId'], id),
      label: json['label'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      cat: json['cat'] as String? ?? 'other',
      time: json['time'] as String? ?? '00:00',
      date: json['date'] as String? ?? 'Hari ini',
      consumtive: json['consumtive'] as bool? ?? false,
      receiptImagePath: json['receiptImagePath'] as String?,
      createdAt: _dateTime(json['createdAt']),
      updatedAt: _dateTime(json['updatedAt']),
    );
  }
}

class TaskItem {
  final String id;
  final String? legacyId;
  final String title;
  final List<String> categories;
  final String description;
  final String deadline;
  final DateTime? dueDate;
  final bool done;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? completedAt;

  TaskItem({
    required this.id,
    this.legacyId,
    required this.title,
    List<String>? categories,
    String? sub,
    this.description = '',
    required this.deadline,
    this.dueDate,
    this.done = false,
    this.createdAt,
    this.updatedAt,
    this.completedAt,
  }) : categories =
           categories ??
           (sub != null && sub.isNotEmpty ? [sub] : const ['Tugas Kuliah']);

  /// Formatted category list string for displays
  String get sub => categories.isNotEmpty ? categories.join(', ') : 'Pribadi';

  /// Label tenggat untuk tampilan. Dihitung dari [dueDate] agar "Besok" atau
  /// "Hari ini" selalu sesuai tanggal sekarang, bukan teks yang tersimpan saat
  /// tugas dibuat.
  String get deadlineLabel =>
      dueDate == null ? deadline : formatDeadline(dueDate!);

  /// Calculates if task is overdue (past deadline)
  bool get isOverdue {
    if (done) return false;
    if (dueDate != null) {
      return dueDate!.isBefore(DateTime.now());
    }
    return false;
  }

  /// Automatically calculates if task is urgent (< 24 hours remaining)
  bool get urgent {
    if (done || isOverdue) return false;
    if (dueDate != null) {
      final now = DateTime.now();
      final diff = dueDate!.difference(now);
      return diff.inHours < 24 && diff.inHours >= 0;
    }
    final lower = deadline.toLowerCase();
    return lower.contains('hari ini') ||
        lower.contains('besok') ||
        lower.contains('23:59') ||
        lower.contains('08:00') ||
        lower.contains('1 hari') ||
        lower.contains('jam');
  }

  TaskItem copyWith({
    String? id,
    String? legacyId,
    String? title,
    List<String>? categories,
    String? sub,
    String? description,
    String? deadline,
    DateTime? dueDate,
    bool? done,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) => TaskItem(
    id: id ?? this.id,
    legacyId: legacyId ?? this.legacyId,
    title: title ?? this.title,
    categories: categories ?? (sub != null ? [sub] : this.categories),
    description: description ?? this.description,
    deadline: deadline ?? this.deadline,
    dueDate: dueDate ?? this.dueDate,
    done: done ?? this.done,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'legacyId': legacyId,
    'title': title,
    'categories': categories,
    'description': description,
    'deadline': deadline,
    'dueDate': dueDate?.toIso8601String(),
    'done': done,
    'createdAt': createdAt?.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
  };

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    final List<String> categories =
        (json['categories'] as List<dynamic>?)
            ?.map((dynamic item) => item.toString())
            .toList() ??
        const <String>['Pribadi'];
    final dynamic rawId = json['id'];
    final String id = _stringId(rawId);
    return TaskItem(
      id: id,
      legacyId: _legacyId(rawId, json['legacyId'], id),
      title: json['title'] as String? ?? '',
      categories: categories,
      description: json['description'] as String? ?? '',
      deadline: json['deadline'] as String? ?? '',
      dueDate: _dateTime(json['dueDate']),
      done: json['done'] as bool? ?? false,
      createdAt: _dateTime(json['createdAt']),
      updatedAt: _dateTime(json['updatedAt']),
      completedAt: _dateTime(json['completedAt']),
    );
  }
}

class ProfileData {
  final String fullName;
  final String email;
  final String nim;
  final String program;
  final String avatarLabel;

  const ProfileData({
    required this.fullName,
    this.email = '',
    this.nim = '',
    this.program = '',
    required this.avatarLabel,
  });

  String get username => fullName;

  static const ProfileData initial = ProfileData(
    fullName: 'M Zidan Ruriano A.G',
    email: 'zidan@aturaja.id',
    nim: '',
    program: '',
    avatarLabel: 'ZR',
  );

  static const ProfileData empty = ProfileData(
    fullName: '',
    email: '',
    nim: '',
    program: '',
    avatarLabel: '',
  );

  /// Membentuk nama tampilan awal dari bagian sebelum `@` pada alamat email.
  ///
  /// Contoh: `budi.santoso@gmail.com` -> `Budi Santoso`.
  static String nameFromEmail(String email) {
    final String trimmed = email.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final int atIndex = trimmed.indexOf('@');
    final String rawLocal = atIndex >= 0
        ? trimmed.substring(0, atIndex)
        : trimmed;
    final String withoutTag = rawLocal.split('+').first;
    final List<String> parts = withoutTag
        .split(RegExp(r'[._\-\s]+'))
        .map((String part) => part.trim())
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return '';
    }
    return parts
        .map(
          (String part) => part.length == 1
              ? part.toUpperCase()
              : '${part[0].toUpperCase()}${part.substring(1)}',
        )
        .join(' ');
  }

  static String initialsFromName(String value) {
    final List<String> parts = value
        .trim()
        .split(RegExp(r'\s+'))
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts[1].substring(0, 1)}'
        .toUpperCase();
  }

  static ProfileData fromEmail(String email) {
    final String trimmedEmail = email.trim();
    final String derivedName = nameFromEmail(trimmedEmail);
    return ProfileData(
      fullName: derivedName,
      email: trimmedEmail,
      avatarLabel: initialsFromName(derivedName),
    );
  }

  /// Melengkapi email, nama, dan inisial yang masih kosong atau masih berisi
  /// placeholder [initial] dengan data dari email akun autentikasi.
  ///
  /// Data yang sudah diisi pengguna tidak ditimpa. Mengembalikan objek yang
  /// sama jika [authEmail] kosong.
  ProfileData reconciledWithAuthEmail(String? authEmail) {
    final String normalizedAuthEmail = authEmail?.trim() ?? '';
    if (normalizedAuthEmail.isEmpty) {
      return this;
    }
    final bool isDifferentFromInitial =
        normalizedAuthEmail.toLowerCase() != initial.email.toLowerCase();
    final bool hasPlaceholderEmail =
        email.trim().toLowerCase() == initial.email.toLowerCase() &&
        isDifferentFromInitial;
    final bool hasPlaceholderName =
        fullName.trim() == initial.fullName && isDifferentFromInitial;

    final String nextEmail = (email.trim().isEmpty || hasPlaceholderEmail)
        ? normalizedAuthEmail
        : email.trim();
    final String nextName = (fullName.trim().isEmpty || hasPlaceholderName)
        ? nameFromEmail(nextEmail)
        : fullName.trim();
    final String nextAvatar =
        (avatarLabel.trim().isEmpty || nextName != fullName)
        ? initialsFromName(nextName)
        : avatarLabel.trim();
    return copyWith(
      fullName: nextName,
      email: nextEmail,
      avatarLabel: nextAvatar,
    );
  }

  ProfileData copyWith({
    String? fullName,
    String? email,
    String? nim,
    String? program,
    String? avatarLabel,
  }) {
    return ProfileData(
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      nim: nim ?? this.nim,
      program: program ?? this.program,
      avatarLabel: avatarLabel ?? this.avatarLabel,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'fullName': fullName,
    'email': email,
    'nim': nim,
    'program': program,
    'avatarLabel': avatarLabel,
  };

  factory ProfileData.fromJson(Map<String, dynamic> json) {
    return ProfileData(
      fullName:
          (json['fullName'] as String?) ?? (json['username'] as String?) ?? '',
      email: json['email'] as String? ?? '',
      nim: json['nim'] as String? ?? '',
      program: json['program'] as String? ?? '',
      avatarLabel: json['avatarLabel'] as String? ?? '',
    );
  }
}

final List<TransactionItem> sampleTransactions = [
  const TransactionItem(
    id: 'tx-1',
    label: 'Batagor depan kampus',
    amount: -15000,
    cat: 'food',
    time: '10:42',
    date: 'Hari ini',
  ),
  const TransactionItem(
    id: 'tx-2',
    label: 'Spotify Premium',
    amount: -54990,
    cat: 'entertainment',
    time: '09:00',
    date: 'Hari ini',
    consumtive: true,
  ),
  const TransactionItem(
    id: 'tx-3',
    label: 'Kiriman Orang Tua',
    amount: 500000,
    cat: 'income',
    time: '08:30',
    date: 'Hari ini',
  ),
  const TransactionItem(
    id: 'tx-4',
    label: 'Grab Food',
    amount: -45000,
    cat: 'food',
    time: '13:15',
    date: 'Kemarin',
    consumtive: true,
  ),
  const TransactionItem(
    id: 'tx-5',
    label: 'Kopi Kenangan',
    amount: -29000,
    cat: 'entertainment',
    time: '07:50',
    date: 'Kemarin',
    consumtive: true,
  ),
];

final DateTime _now = DateTime.now();

final List<TaskItem> sampleTasks = [
  TaskItem(
    id: 'task-1',
    title: 'Laporan Praktikum Pemrograman Web (Modul 5)',
    categories: const ['Tugas Kuliah'],
    description: 'Buat REST API backend dengan Laravel/Express dan frontend React/Flutter. Sertakan file SQL database, Postman collection, dan screenshot hasil run.',
    deadline: 'Hari ini, 23:59',
    dueDate: DateTime(_now.year, _now.month, _now.day, 23, 59),
  ),
  TaskItem(
    id: 'task-2',
    title: 'Quiz Bab 4 Probabilitas & Statistik',
    categories: const ['Tugas Kuliah', 'Pribadi'],
    description: 'Pelajari distribusi Normal, Binomial, dan Regresi Linear. Siapkan kalkulator saintifik dan kertas HVS sebelum quiz dibuka di portal LMS kampus.',
    deadline: 'Besok, 08:00',
    dueDate: _now.add(const Duration(hours: 18)),
  ),
  TaskItem(
    id: 'task-3',
    title: 'Ambil Laundry Sehari Selesai & Cuci Sepatu',
    categories: const ['Laundry', 'Pribadi'],
    description: 'Ambil 4.5 kg baju bersih di Laundry Kilat Express depan gang. Jangan lupa bayar Rp28.000 via QRIS dan minta nota transaksi.',
    deadline: 'Hari ini, 18:00',
    dueDate: DateTime(_now.year, _now.month, _now.day, 18, 0),
  ),
  TaskItem(
    id: 'task-4',
    title: 'Latihan Routine Calisthenics & Jogging 5KM',
    categories: const ['Olahraga', 'Pribadi'],
    description: 'Target lari 5 km keliling lapangan gelanggang olahraga kampus dilanjutkan push-up 4 set dan pull-up 3 set untuk menjaga kebugaran tubuh.',
    deadline: 'Besok, 16:30',
    dueDate: _now.add(const Duration(hours: 26)),
  ),
  TaskItem(
    id: 'task-5',
    title: 'Bayar Uang Kos Bulan Ini & Token Listrik PLN',
    categories: const ['Keuangan', 'Pribadi'],
    description: 'Transfer uang sewa kamar kos Rp650.000 ke rekening Ibu Kos + Beli token listrik PLN Rp50.000 di aplikasi mobile banking.',
    deadline: '2 hari lagi, 12:00',
    dueDate: _now.add(const Duration(days: 2)),
  ),
  TaskItem(
    id: 'task-6',
    title: 'Rapat Pleno BEM & Penyusunan Proposal Event',
    categories: const ['Organisasi', 'Tugas Kuliah'],
    description: 'Rapat kerja gabungan divisi Acara dan Humas di Sekretariat BEM Lt.2. Agenda utama pembahasan sponsorship dan timeline Dies Natalis.',
    deadline: '3 hari lagi',
    dueDate: _now.add(const Duration(days: 3)),
  ),
  TaskItem(
    id: 'task-7',
    title: 'Belanja Sembako & Meal Prep Mingguan Hemat',
    categories: const ['Pribadi', 'Keuangan'],
    description: 'Belanja dada ayam, telur, sayur mayur, dan buah di Pasar Tradisional terdekat untuk stok makanan hemat seminggu anak kos.',
    deadline: 'Sabtu, 09:00',
    dueDate: _now.add(const Duration(days: 4)),
  ),
  TaskItem(
    id: 'task-8',
    title: 'Riset Topik Skripsi & Review 3 Jurnal SINTA 2',
    categories: const ['Tugas Kuliah', 'Pribadi'],
    description: 'Cari dan rangkum 3 jurnal penelitian terbaru tentang penerapan Machine Learning/AI pada Aplikasi Mobile. Siapkan draft latar belakang.',
    deadline: 'Minggu depan',
    dueDate: _now.add(const Duration(days: 7)),
  ),
  TaskItem(
    id: 'task-9',
    title: 'Diskusi Kelompok Makalah Kewirausahaan Digital',
    categories: const ['Tugas Kuliah', 'Organisasi'],
    description: 'Brainstorming ide bisnis Startup Digital bersama tim di Co-Working Space perpustakaan. Finalisasi slide presentasi Canva.',
    deadline: 'Selesai',
    dueDate: _now.add(const Duration(days: -1)),
    done: true,
  ),
  TaskItem(
    id: 'task-10',
    title: 'Pengisian Form KRS & Verifikasi Dosen Pembimbing',
    categories: const ['Tugas Kuliah', 'Keuangan'],
    description: 'Konsultasi KRS matakuliah semester 5 dengan Dosen Pembimbing Akademik, cetak lembar persetujuan, dan unggah ke Portal Akademik Kampus.',
    deadline: 'Selesai',
    dueDate: _now.add(const Duration(days: -2)),
    done: true,
  ),
];
