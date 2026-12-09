import '../../utils/task_schedule.dart';

/// Konteks semantik penafsiran waktu: tugas berorientasi masa depan,
/// sedangkan transaksi berorientasi hari ini / masa lalu.
enum TemporalContext { task, transaction }

/// Hasil resolusi waktu deterministik dari ekspresi bahasa Indonesia.
class TemporalResolution {
  final DateTime? date; // Tanggal absolut (00:00)
  final ClockTime? time; // Jam absolut jika disebut secara eksplisit/implisit
  final String? rawExpression;
  final String? recurrence; // Mis. 'weekly:monday', 'monthly:end'
  final bool hasDayDateConflict;
  final String? conflictMessage;
  final bool isVague; // Mis. "kayaknya minggu depan" tanpa hari pasti
  final bool isConditional; // Mis. "kalau dosen masuk besok"

  const TemporalResolution({
    this.date,
    this.time,
    this.rawExpression,
    this.recurrence,
    this.hasDayDateConflict = false,
    this.conflictMessage,
    this.isVague = false,
    this.isConditional = false,
  });

  String? get isoDate => date == null
      ? null
      : '${date!.year.toString().padLeft(4, '0')}-'
            '${date!.month.toString().padLeft(2, '0')}-'
            '${date!.day.toString().padLeft(2, '0')}';

  String? get hhmm => time == null
      ? null
      : '${time!.hour.toString().padLeft(2, '0')}:'
            '${time!.minute.toString().padLeft(2, '0')}';

  bool get hasAny => date != null || time != null || recurrence != null;
}

/// Engine resolusi tanggal & waktu bahasa Indonesia yang 100% deterministik.
///
/// Menangani timezone WIB (UTC+7), pergantian bulan/tahun/kabisat, konflik
/// hari-vs-tanggal, koreksi di tengah kalimat ("Senin, eh Selasa aja"),
/// dan ekspresi waktu natural seperti "setengah 8" & "jam 8 kurang 15".
class TemporalResolver {
  TemporalResolver._();

  static const Map<String, int> _indonesianNumbers = <String, int>{
    'satu': 1,
    'se': 1,
    'dua': 2,
    'tiga': 3,
    'empat': 4,
    'lima': 5,
    'enam': 6,
    'tujuh': 7,
    'delapan': 8,
    'sembilan': 9,
    'sepuluh': 10,
    'sebelas': 11,
    'dua belas': 12,
    'empat belas': 14,
    'lima belas': 15,
    'dua puluh': 20,
    'tiga puluh': 30,
  };

  static const Map<String, int> _monthNames = <String, int>{
    'jan': 1,
    'januari': 1,
    'feb': 2,
    'februari': 2,
    'mar': 3,
    'maret': 3,
    'apr': 4,
    'april': 4,
    'mei': 5,
    'jun': 6,
    'juni': 6,
    'jul': 7,
    'juli': 7,
    'agu': 8,
    'ags': 8,
    'agustus': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'okt': 10,
    'oktober': 10,
    'nov': 11,
    'november': 11,
    'des': 12,
    'desember': 12,
  };

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime _endOfMonth(int year, int month) => DateTime(year, month + 1, 0);

  static int? _parseWeekday(String token) {
    return switch (token) {
      'senin' => DateTime.monday,
      'selasa' => DateTime.tuesday,
      'rabu' => DateTime.wednesday,
      'kamis' => DateTime.thursday,
      'jumat' || "jum'at" => DateTime.friday,
      'sabtu' => DateTime.saturday,
      'minggu' || 'ahad' => DateTime.sunday,
      _ => null,
    };
  }

  /// Jika pengguna mengoreksi dirinya sendiri di tengah kalimat
  /// (mis. "Senin, eh Selasa aja deh" / "bukan Senin tapi Rabu"),
  /// fokuskan resolusi waktu pada bagian setelah kata koreksi.
  static String _applySelfCorrection(String text) {
    final RegExpMatch? correction = RegExp(
      r'\b(?:eh|ralat|maksudnya|bukan\s+\S+\s+(?:tapi|melainkan)|ganti\s+ke|pindah(?:in)?\s+ke)\b\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (correction != null) {
      final String tail = correction.group(1)!.trim();
      if (tail.isNotEmpty) {
        return tail;
      }
    }
    return text;
  }

  /// Resolusi penuh tanggal, jam, pengulangan, dan deteksi konflik.
  static TemporalResolution resolve(
    String input, {
    DateTime? now,
    TemporalContext context = TemporalContext.task,
  }) {
    final DateTime ref = now ?? nowInWib();
    final DateTime today = _dateOnly(ref);
    final String effective = _applySelfCorrection(input);
    final String lower = effective.toLowerCase();

    final bool isConditional = RegExp(
      r'\b(?:kalau|kalo|jika|misal(?:nya)?|seandainya|andaikan)\b',
    ).hasMatch(input.toLowerCase());
    final bool isVague = RegExp(
      r'\b(?:kayaknya|kayanya|mungkin|sepertinya|kira-kira|entah|belum pasti)\b',
    ).hasMatch(input.toLowerCase());

    // 1. Deteksi pola berulang (recurrence)
    String? recurrence;
    final RegExpMatch? recurringWeekday = RegExp(
      r"\b(?:setiap|tiap)\s+(?:hari\s+)?(senin|selasa|rabu|kamis|jum'?at|sabtu|minggu|ahad)\b",
    ).firstMatch(lower);
    if (recurringWeekday != null) {
      recurrence = 'weekly:${recurringWeekday.group(1)}';
    } else if (RegExp(r'\b(?:setiap|tiap)\s+akhir\s+bulan\b').hasMatch(lower)) {
      recurrence = 'monthly:end';
    } else if (RegExp(r'\b(?:setiap|tiap)\s+awal\s+bulan\b').hasMatch(lower)) {
      recurrence = 'monthly:start';
    } else if (RegExp(r'\b(?:setiap|tiap)\s+hari\b').hasMatch(lower)) {
      recurrence = 'daily';
    }

    // 2. Resolusi jam natural
    ClockTime? time = _resolveTime(lower);

    // 3. Resolusi tanggal eksplisit & relatif
    DateTime? date;
    String? rawExpr;
    int? explicitWeekdayMentioned;

    // 3a. Tanggal eksplisit dengan nama bulan: "7 Desember 2026" / "15 Des"
    final RegExpMatch? namedMonth = RegExp(
      r'\b(\d{1,2})\s+(januari|jan|februari|feb|maret|mar|april|apr|mei|juni|jun|juli|jul|agustus|agu|ags|september|sept|sep|oktober|okt|november|nov|desember|des)(?:\s+(\d{4}))?\b',
    ).firstMatch(lower);
    if (namedMonth != null) {
      final int day = int.parse(namedMonth.group(1)!);
      final int month = _monthNames[namedMonth.group(2)!]!;
      final int year =
          int.tryParse(namedMonth.group(3) ?? '') ??
          ((context == TemporalContext.task &&
                  DateTime(today.year, month, day).isBefore(today))
              ? today.year + 1
              : today.year);
      final DateTime candidate = DateTime(year, month, day);
      if (candidate.year == year &&
          candidate.month == month &&
          candidate.day == day) {
        date = candidate;
        rawExpr = namedMonth.group(0);
      }
    }

    // 3b. ISO / numerik: yyyy-mm-dd atau d/m/yyyy
    if (date == null) {
      final RegExpMatch? isoOrNum = RegExp(
        r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b|\b(\d{1,2})/(\d{1,2})(?:/(\d{4}))?\b',
      ).firstMatch(lower);
      if (isoOrNum != null) {
        date = parseDueDate(isoOrNum.group(0)!, now: ref);
        rawExpr = isoOrNum.group(0);
      }
    }

    // 3c. "tanggal N [bulan ini/depan]"
    if (date == null) {
      final RegExpMatch? tgl = RegExp(
        r'\b(?:tanggal|tgl\.?)\s+(\d{1,2})(?:\s+bulan\s+(ini|depan|lalu))?\b',
      ).firstMatch(lower);
      if (tgl != null) {
        final int day = int.parse(tgl.group(1)!);
        final String? monthMod = tgl.group(2);
        int year = today.year;
        int month = today.month;
        if (monthMod == 'depan') {
          month += 1;
        } else if (monthMod == 'lalu') {
          month -= 1;
        } else if (monthMod == null &&
            context == TemporalContext.task &&
            day < today.day) {
          month += 1;
        }
        final DateTime candidate = DateTime(year, month, day);
        if (candidate.day == day) {
          date = _dateOnly(candidate);
          rawExpr = tgl.group(0);
        }
      }
    }

    // 3d. Awal bulan depan / akhir bulan / akhir pekan
    if (date == null && RegExp(r'\bawal\s+bulan\s+depan\b').hasMatch(lower)) {
      date = DateTime(today.year, today.month + 1, 1);
      rawExpr = 'awal bulan depan';
    } else if (date == null && RegExp(r'\bakhir\s+bulan\s+depan\b').hasMatch(lower)) {
      date = _endOfMonth(today.year, today.month + 1);
      rawExpr = 'akhir bulan depan';
    } else if (date == null && RegExp(r'\bakhir\s+bulan\b').hasMatch(lower)) {
      date = _endOfMonth(today.year, today.month);
      rawExpr = 'akhir bulan';
    } else if (date == null &&
        RegExp(r'\b(?:akhir\s+pekan|weekend)\b').hasMatch(lower)) {
      final int diffToSaturday = (DateTime.saturday - today.weekday + 7) % 7;
      date = today.add(Duration(days: diffToSaturday));
      rawExpr = 'akhir pekan';
    }

    // 3d-bis. Nama hari dengan modifier eksplisit ("jumat besok", "senin depan", "sabtu ini")
    // HARUS dicek sebelum "besok" tunggal agar "jumat besok" tidak jatuh ke besok (+1 hari).
    // Catatan: "minggu depan" tanpa kata "hari" berarti pekan depan (+7 hari), bukan hari Minggu.
    if (date == null) {
      final RegExpMatch? qualifiedWeekday = RegExp(
        r"\b(hari\s+)?(senin|selasa|rabu|kamis|jum'?at|sabtu|minggu|ahad)\s+(depan|besok|ini)\b",
      ).firstMatch(lower);
      if (qualifiedWeekday != null) {
        final bool hasHariPrefix = qualifiedWeekday.group(1) != null;
        final String token = qualifiedWeekday.group(2)!;
        final String mod = qualifiedWeekday.group(3)!;
        final bool isNextWeekPhrase =
            token == 'minggu' && mod == 'depan' && !hasHariPrefix;
        if (!isNextWeekPhrase) {
          final int? target = _parseWeekday(token);
          explicitWeekdayMentioned = target;
          if (target != null) {
            int diff = (target - today.weekday + 7) % 7;
            if (diff == 0 && mod != 'ini') {
              diff = 7;
            }
            date = today.add(Duration(days: diff));
            rawExpr = qualifiedWeekday.group(0);
          }
        }
      }
    }

    // 3e. Kemarin lusa / kemarin / tadi pagi / tadi malam / besok / lusa / hari ini / nanti malam
    if (date == null) {
      final RegExpMatch? daysAgoNum = RegExp(
        r'\b(\d{1,3}|satu|dua|tiga|empat|lima|enam|tujuh|sepuluh|empat belas)\s+hari\s+(?:yang\s+)?lalu\b',
      ).firstMatch(lower);
      final RegExpMatch? daysAheadNum = RegExp(
        r'\b(\d{1,3}|satu|dua|tiga|empat|lima|enam|tujuh|sepuluh|empat belas)\s+hari\s+lagi\b',
      ).firstMatch(lower);
      final RegExpMatch? weeksAheadNum = RegExp(
        r'\b(\d{1,2}|satu|dua|tiga|empat)\s+minggu\s+lagi\b',
      ).firstMatch(lower);
      final RegExpMatch? hMinus = RegExp(r'\bh\s*-\s*(\d{1,2})\b').firstMatch(
        lower,
      );

      if (RegExp(
        r'\b(?:kemarin\s+lusa|kemarin\s*nya(?:\s+lagi)?|kemaren\s*nya(?:\s+lagi)?)\b',
      ).hasMatch(lower)) {
        date = today.subtract(const Duration(days: 2));
        rawExpr = 'kemarin lusa';
      } else if (daysAgoNum != null) {
        final int n =
            int.tryParse(daysAgoNum.group(1)!) ??
            _indonesianNumbers[daysAgoNum.group(1)!] ??
            1;
        date = today.subtract(Duration(days: n));
        rawExpr = daysAgoNum.group(0);
      } else if (RegExp(r'\b(?:kemarin|kemaren|kmrn)\b').hasMatch(lower)) {
        // Cek apakah "Senin kemarin" / "<hari> kemarin"
        final RegExpMatch? pastWeekday = RegExp(
          r"\b(senin|selasa|rabu|kamis|jum'?at|sabtu|minggu|ahad)\s+(?:kemarin|kmrn|lalu)\b",
        ).firstMatch(lower);
        if (pastWeekday != null) {
          final int target = _parseWeekday(pastWeekday.group(1)!)!;
          int diff = (today.weekday - target + 7) % 7;
          if (diff == 0) diff = 7;
          date = today.subtract(Duration(days: diff));
          rawExpr = pastWeekday.group(0);
        } else {
          date = today.subtract(const Duration(days: 1));
          rawExpr = 'kemarin';
        }
      } else if (RegExp(r'\btadi\s+malam\b|\bsemalam\b').hasMatch(lower)) {
        // Sebelum jam 12 siang, "tadi malam" merujuk ke malam kemarin.
        date = ref.hour < 12 ? today.subtract(const Duration(days: 1)) : today;
        rawExpr = 'tadi malam';
      } else if (RegExp(r'\btadi\s+(?:pagi|siang|sore)\b|\btadi\b').hasMatch(lower)) {
        date = today;
        rawExpr = 'tadi';
      } else if (RegExp(
        r'\b(?:lusa|besok\s*nya(?:\s+lagi)?|besok\s+lagi|bsk\s*nya(?:\s+lagi)?|keesokan\s+harinya)\b',
      ).hasMatch(lower)) {
        date = today.add(const Duration(days: 2));
        rawExpr = 'lusa';
      } else if (RegExp(r'\b(?:besok|bsk)\b').hasMatch(lower)) {
        date = today.add(const Duration(days: 1));
        rawExpr = 'besok';
      } else if (daysAheadNum != null) {
        final int n =
            int.tryParse(daysAheadNum.group(1)!) ??
            _indonesianNumbers[daysAheadNum.group(1)!] ??
            1;
        date = today.add(Duration(days: n));
        rawExpr = daysAheadNum.group(0);
      } else if (weeksAheadNum != null) {
        final int n =
            int.tryParse(weeksAheadNum.group(1)!) ??
            _indonesianNumbers[weeksAheadNum.group(1)!] ??
            1;
        date = today.add(Duration(days: n * 7));
        rawExpr = weeksAheadNum.group(0);
      } else if (RegExp(r'\bminggu\s+depan\b').hasMatch(lower)) {
        // Jangan mengarang tanggal spesifik jika kalimat jelas spekulatif ("kayaknya minggu depan")
        if (!isVague) {
          date = today.add(const Duration(days: 7));
        }
        rawExpr = 'minggu depan';
      } else if (RegExp(r'\b(?:hari\s+ini|nanti\s+malam|malam\s+ini|nanti\s+sore|sore\s+ini)\b')
          .hasMatch(lower)) {
        date = today;
        rawExpr = 'hari ini';
      } else if (hMinus != null) {
        // H-1 tanpa tanggal acara tidak bisa disimpulkan sepihak
        rawExpr = hMinus.group(0);
      }
    }

    // 3f. Nama hari: Senin..Minggu (+ kemarin/lalu/depan/ini)
    final RegExpMatch? weekdayMatch = RegExp(
      r"\b(?:hari\s+)?(senin|selasa|rabu|kamis|jum'?at|sabtu|minggu|ahad)(?:\s+(depan|besok|ini|kemarin|kmrn|lalu))?\b",
    ).firstMatch(lower);
    if (weekdayMatch != null) {
      final int? target = _parseWeekday(weekdayMatch.group(1)!);
      final String? mod = weekdayMatch.group(2);
      explicitWeekdayMentioned = target;
      if (date == null && target != null) {
        if (mod == 'kemarin' || mod == 'kmrn' || mod == 'lalu') {
          int diff = (today.weekday - target + 7) % 7;
          if (diff == 0) diff = 7;
          date = today.subtract(Duration(days: diff));
        } else if (context == TemporalContext.transaction &&
            mod != 'depan' &&
            mod != 'besok') {
          // Untuk transaksi masa lalu ("Senin beli buku"), cari hari terakhir <= hari ini
          final int diff = (today.weekday - target + 7) % 7;
          date = today.subtract(Duration(days: diff));
        } else {
          // Untuk tugas/jadwal: cari hari yang akan datang
          int diff = (target - today.weekday + 7) % 7;
          if (diff == 0 && mod != 'ini') {
            diff = 7;
          }
          date = today.add(Duration(days: diff));
        }
        rawExpr = weekdayMatch.group(0);
      }
    }

    // 4. Deteksi konflik antara nama hari eksplisit dan tanggal eksplisit
    // Misal: "Senin 8 Desember 2026" (padahal 8 Des 2026 adalah Selasa)
    bool hasConflict = false;
    String? conflictMsg;
    if (date != null &&
        explicitWeekdayMentioned != null &&
        date.weekday != explicitWeekdayMentioned) {
      hasConflict = true;
      final String mentionedName = indonesianWeekdayName(
        explicitWeekdayMentioned,
      );
      final String actualName = indonesianWeekdayName(date.weekday);
      conflictMsg =
          'Tanggal ${date.day}/${date.month}/${date.year} adalah hari $actualName, '
          'bukan hari $mentionedName. Mau pakai hari $mentionedName atau tanggal ${date.day}/${date.month}?';
    }

    return TemporalResolution(
      date: date,
      time: time,
      rawExpression: rawExpr,
      recurrence: recurrence,
      hasDayDateConflict: hasConflict,
      conflictMessage: conflictMsg,
      isVague: isVague,
      isConditional: isConditional,
    );
  }

  /// Parsing jam natural bahasa Indonesia termasuk:
  /// - "setengah 8" -> 07:30 ("setengah 8 malam" -> 19:30)
  /// - "jam 8 kurang 15" -> 07:45
  /// - "sebelum jam 12" -> 12:00
  /// - "jam 7 malam", "pukul 07.30", "20:00"
  /// - "besok pagi" (08:00), "besok sore" (16:00), "nanti malam" (20:00)
  static ClockTime? _resolveTime(String lower) {
    // 1. "setengah N [pagi/siang/sore/malam]" -> (N-1):30
    final RegExpMatch? halfPast = RegExp(
      r'\b(?:jam\s+|pukul\s+)?setengah\s+(\d{1,2})\s*(pagi|siang|sore|malam)?\b',
    ).firstMatch(lower);
    if (halfPast != null) {
      int baseHour = int.parse(halfPast.group(1)!);
      final String? period = halfPast.group(2);
      if (baseHour >= 1 && baseHour <= 12) {
        final int adjusted = applyDayPeriod(baseHour, period);
        final int hour = (adjusted - 1 + 24) % 24;
        return (hour: hour, minute: 30);
      }
    }

    // 2. "jam N kurang M [pagi/siang/sore/malam]"
    final RegExpMatch? minusMin = RegExp(
      r'\b(?:jam|pukul|pk\.?)\s*(\d{1,2})\s+kurang\s+(\d{1,2}|seperempat)\s*(pagi|siang|sore|malam)?\b',
    ).firstMatch(lower);
    if (minusMin != null) {
      final int rawHour = int.parse(minusMin.group(1)!);
      final int minus = minusMin.group(2) == 'seperempat'
          ? 15
          : int.parse(minusMin.group(2)!);
      final int adjusted = applyDayPeriod(rawHour, minusMin.group(3));
      if (adjusted >= 0 && adjusted <= 23 && minus > 0 && minus < 60) {
        final int totalMin = (adjusted * 60 - minus + 1440) % 1440;
        return (hour: totalMin ~/ 60, minute: totalMin % 60);
      }
    }

    // 3. "jam N lewat/lebih M"
    final RegExpMatch? plusMin = RegExp(
      r'\b(?:jam|pukul|pk\.?)\s*(\d{1,2})\s+(?:lewat|lebih)\s+(\d{1,2}|seperempat)\s*(pagi|siang|sore|malam)?\b',
    ).firstMatch(lower);
    if (plusMin != null) {
      final int rawHour = int.parse(plusMin.group(1)!);
      final int plus = plusMin.group(2) == 'seperempat'
          ? 15
          : int.parse(plusMin.group(2)!);
      final int adjusted = applyDayPeriod(rawHour, plusMin.group(3));
      if (adjusted >= 0 && adjusted <= 23 && plus >= 0 && plus < 60) {
        return (hour: adjusted, minute: plus);
      }
    }

    // 4. Parser standar ("jam 7 malam", "08:00", "pukul 07.30", "sebelum jam 12")
    final ClockTime? standard = parseClockTime(lower);
    if (standard != null) {
      return standard;
    }

    // 5. Periode waktu tanpa angka jam hanya untuk ungkapan jadwal spesifik
    if (RegExp(r'\b(?:besok|nanti|hari ini)\s+pagi\b').hasMatch(lower)) {
      return (hour: 8, minute: 0);
    }
    if (RegExp(r'\b(?:besok|nanti|hari ini)\s+siang\b').hasMatch(lower)) {
      return (hour: 12, minute: 0);
    }
    if (RegExp(r'\b(?:besok|nanti|hari ini)\s+sore\b').hasMatch(lower)) {
      return (hour: 16, minute: 0);
    }
    if (RegExp(r'\b(?:besok|nanti|malam ini)\s*malam\b|\bnanti\s+malam\b|\bmalam\s+ini\b')
        .hasMatch(lower)) {
      return (hour: 20, minute: 0);
    }
    return null;
  }

  /// Memvalidasi tanggal dari AI terhadap teks sumber pengguna:
  /// - Jika teks menyebut hari eksplisit (mis. "hari Senin") dan AI mengembalikan
  ///   tanggal yang BUKAN hari Senin (mis. malah hari ini), gunakan hasil
  ///   deterministik dari [TemporalResolver]!
  static TemporalResolution reconcileWithAi({
    required String sourceText,
    String? aiDate,
    String? aiTime,
    DateTime? now,
    TemporalContext context = TemporalContext.task,
  }) {
    final DateTime ref = now ?? nowInWib();
    final TemporalResolution local = resolve(
      sourceText,
      now: ref,
      context: context,
    );

    if (local.hasDayDateConflict) {
      return local;
    }

    DateTime? parsedAiDate;
    if (aiDate != null && aiDate.trim().isNotEmpty) {
      final RegExpMatch? m = RegExp(
        r'^(\d{4})-(\d{1,2})-(\d{1,2})',
      ).firstMatch(aiDate.trim());
      if (m != null) {
        final int y = int.parse(m.group(1)!);
        final int mo = int.parse(m.group(2)!);
        final int d = int.parse(m.group(3)!);
        final DateTime c = DateTime(y, mo, d);
        if (c.year == y && c.month == mo && c.day == d) {
          parsedAiDate = c;
        }
      }
    }

    ClockTime? parsedAiTime;
    if (aiTime != null && aiTime.trim().isNotEmpty) {
      final RegExpMatch? m = RegExp(
        r'^(\d{1,2}):(\d{2})',
      ).firstMatch(aiTime.trim());
      if (m != null) {
        final int h = int.parse(m.group(1)!);
        final int mi = int.parse(m.group(2)!);
        if (h >= 0 && h <= 23 && mi >= 0 && mi <= 59) {
          parsedAiTime = (hour: h, minute: mi);
        }
      }
    }

    // Jika ekspresi relatif merujuk ke klausa sebelumnya ("besoknya lagi",
    // "kemarinnya lagi") dan tanggal terangkai sudah dihitung, pertahankan
    // parsedAiDate agar rantai 3+ hari atau Senin->besoknya tetap utuh.
    final bool isChainedRelative = RegExp(
      r'\b(?:besok\s*nya(?:\s+lagi)?|bsk\s*nya(?:\s+lagi)?|keesokan\s+harinya|hari\s+berikutnya|kemarin\s*nya(?:\s+lagi)?|kemaren\s*nya(?:\s+lagi)?)\b',
      caseSensitive: false,
    ).hasMatch(sourceText);
    // Jika teks sumber eksplisit menyebut tanggal/hari, tanggal deterministik
    // dari kode Dart menang atas tebakan kalender AI.
    final DateTime? finalDate = (isChainedRelative && parsedAiDate != null)
        ? parsedAiDate
        : (local.date ?? (local.isVague ? null : parsedAiDate));
    final ClockTime? finalTime = local.time ?? parsedAiTime;

    return TemporalResolution(
      date: finalDate,
      time: finalTime,
      rawExpression: local.rawExpression,
      recurrence: local.recurrence,
      hasDayDateConflict: local.hasDayDateConflict,
      conflictMessage: local.conflictMessage,
      isVague: local.isVague,
      isConditional: local.isConditional,
    );
  }
}
