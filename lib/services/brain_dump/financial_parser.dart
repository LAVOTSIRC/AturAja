/// Klasifikasi semantik keuangan untuk mencegah pencatatan transaksi yang salah.
enum FinancialKind {
  expense,
  income,
  plannedExpense,
  internalTransfer,
  debt,
  receivable,
  debtPayment,
  refund,
  savings,
  budget,
  query,
  correction,
  cancelled,
  none,
}

class ParsedAmount {
  final int amount;
  final bool isApproximate;
  final String raw;

  const ParsedAmount({
    required this.amount,
    required this.raw,
    this.isApproximate = false,
  });
}

class FinancialInterpretation {
  final FinancialKind kind;
  final ParsedAmount? parsedAmount;
  final String? suggestedCategory;
  final String? reason;

  const FinancialInterpretation({
    required this.kind,
    this.parsedAmount,
    this.suggestedCategory,
    this.reason,
  });

  /// Apakah aplikasi AturAja mendukung pencatatan langsung sebagai transaksi.
  bool get isDirectlyRecordableTransaction =>
      kind == FinancialKind.expense ||
      kind == FinancialKind.income ||
      kind == FinancialKind.refund ||
      kind == FinancialKind.debtPayment;
}

/// Parser nominal dan interpreter semantik keuangan deterministik (integer-safe).
class FinancialParser {
  FinancialParser._();

  /// Mengekstrak nominal Rupiah sebagai [int] (bebas floating-point error).
  ///
  /// Mendukung: `10k`, `10rb`, `10 ribu`, `10 rebu`, `10.000`, `Rp10.000`,
  /// `1,5 juta`, `1.5jt`, `2 juta 500 ribu`, `25 ribuan` (approximate).
  static ParsedAmount? parseAmount(String text) {
    final String lower = text.toLowerCase();

    // 0. Bahasa gaul & bilangan kata Indonesia yang umum
    const Map<String, int> slangAmounts = <String, int>{
      'setengah juta': 500000,
      'sejuta': 1000000,
      'seratus ribu': 100000,
      'goceng': 5000,
      'ceban': 10000,
      'goban': 50000,
      'gocap': 50000,
    };
    for (final MapEntry<String, int> entry in slangAmounts.entries) {
      if (RegExp('\\b${RegExp.escape(entry.key)}\\b').hasMatch(lower)) {
        return ParsedAmount(amount: entry.value, raw: entry.key);
      }
    }

    // 1. Nominal majemuk: "2 juta 500 ribu" / "1 jt 250 rb"
    final RegExpMatch? compound = RegExp(
      r'(?:rp\.?\s*)?(\d{1,3})\s*(?:juta|jt)\s+(\d{1,3})\s*(?:ribu|ribuan|rebu|rb|k)\b',
    ).firstMatch(lower);
    if (compound != null) {
      final int millions = int.parse(compound.group(1)!);
      final int thousands = int.parse(compound.group(2)!);
      return ParsedAmount(
        amount: millions * 1000000 + thousands * 1000,
        raw: compound.group(0)!,
      );
    }

    // 2. Desimal juta/ribu: "1,5 juta", "1.5jt", "2,5rb" (pakai aritmetika integer!)
    final RegExpMatch? decimalUnit = RegExp(
      r'(?:rp\.?\s*)?(\d+)[,.](\d{1,3})\s*(juta|jt|ribu|ribuan|rebu|rb|k)\b',
    ).firstMatch(lower);
    if (decimalUnit != null) {
      final int whole = int.parse(decimalUnit.group(1)!);
      final String fracStr = decimalUnit.group(2)!;
      final String unit = decimalUnit.group(3)!;
      final int multiplier = (unit == 'juta' || unit == 'jt') ? 1000000 : 1000;
      final int divisor = switch (fracStr.length) {
        1 => 10,
        2 => 100,
        _ => 1000,
      };
      final int frac = int.parse(fracStr);
      final int total = whole * multiplier + (frac * multiplier) ~/ divisor;
      return ParsedAmount(
        amount: total,
        raw: decimalUnit.group(0)!,
        isApproximate: unit == 'ribuan',
      );
    }

    // 3. Integer dengan satuan: "10k", "10rb", "10 ribu", "10 rebu", "25 ribuan", "3 juta"
    final RegExpMatch? intUnit = RegExp(
      r'(?:rp\.?\s*)?(\d+)\s*(juta|jt|ribuan|ribu|rebu|rb|k)\b',
    ).firstMatch(lower);
    if (intUnit != null) {
      final int n = int.parse(intUnit.group(1)!);
      final String unit = intUnit.group(2)!;
      final int multiplier = (unit == 'juta' || unit == 'jt') ? 1000000 : 1000;
      final bool approx =
          unit == 'ribuan' ||
          RegExp(r'\b(?:sekitar|kira-kira|kurang lebih|~)\s*' +
                  RegExp.escape(intUnit.group(0)!))
              .hasMatch(lower);
      return ParsedAmount(
        amount: n * multiplier,
        raw: intUnit.group(0)!,
        isApproximate: approx,
      );
    }

    // 4. Nominal dengan Rp atau pemisah ribuan: "Rp10.000", "Rp 15000", "25.000"
    final RegExpMatch? formatted = RegExp(
      r'(?:rp\.?\s*(\d{1,3}(?:[.,]\d{3})+|\d{3,9}))|\b(\d{1,3}(?:\.\d{3})+)\b',
    ).firstMatch(lower);
    if (formatted != null) {
      final String rawDigits = (formatted.group(1) ?? formatted.group(2)!)
          .replaceAll(RegExp(r'[^0-9]'), '');
      final int? parsed = int.tryParse(rawDigits);
      if (parsed != null && parsed >= 100) {
        return ParsedAmount(amount: parsed, raw: formatted.group(0)!);
      }
    }

    // 5. Angka polos >= 500 yang bukan jam/tahun/tanggal/bab
    final String stripped = lower
        .replaceAll(RegExp(r'\b\d{4}-\d{1,2}-\d{1,2}\b'), ' ')
        .replaceAll(RegExp(r'\b(?:jam|pukul|pk\.?)\s*\d{1,2}(?:[:.]\d{2})?\b'), ' ')
        .replaceAll(RegExp(r'\b(?:tanggal|tgl\.?|bab|modul|h-)\s*\d+\b'), ' ');
    final RegExpMatch? bare = RegExp(r'\b(\d{4,9})\b').firstMatch(stripped);
    if (bare != null) {
      final int? value = int.tryParse(bare.group(1)!);
      if (value != null && value >= 500 && !(value >= 2020 && value <= 2035)) {
        return ParsedAmount(amount: value, raw: bare.group(0)!);
      }
    }

    return null;
  }

  /// Mengklasifikasikan maksud keuangan secara semantik.
  static FinancialInterpretation interpret(String text) {
    final String lower = text.toLowerCase().trim();
    final ParsedAmount? amount = parseAmount(text);

    // 1. Pembatalan / negasi
    if (RegExp(
      r'\b(?:gak\s+jadi|ga\s+jadi|nggak\s+jadi|tidak\s+jadi|batal|cancel|jangan\s+(?:catat|buat|masukkan))\b',
    ).hasMatch(lower)) {
      return FinancialInterpretation(
        kind: FinancialKind.cancelled,
        parsedAmount: amount,
        reason: 'Pengguna membatalkan atau melarang pencatatan.',
      );
    }

    // 2. Pertanyaan / simulasi keuangan ("kalau aku beli HP 3 juta, sisa uangku berapa?")
    if (RegExp(
          r'\b(?:berapa|sisa\s+(?:uang|saldo|duit)|total\s+(?:pengeluaran|pemasukan)|cukup\s+(?:gak|ga|nggak|tidak))\b',
        ).hasMatch(lower) ||
        (lower.contains('?') &&
            RegExp(r'\b(?:kalau|kalo|jika|sisa|saldo|uangku|duitku)\b')
                .hasMatch(lower))) {
      return FinancialInterpretation(
        kind: FinancialKind.query,
        parsedAmount: amount,
        reason: 'Pertanyaan atau simulasi keuangan, bukan transaksi baru.',
      );
    }

    // 3. Koreksi transaksi sebelumnya ("eh yang bensin tadi 35rb, bukan 30rb")
    if (RegExp(
      r'\b(?:eh\s+yang|ralat|bukan\s+(?:rp\.?\s*)?\d+|seharusnya|harusnya\s+(?:rp\.?\s*)?\d+|ubah\s+nominal|ganti\s+jadi)\b',
    ).hasMatch(lower)) {
      return FinancialInterpretation(
        kind: FinancialKind.correction,
        parsedAmount: amount,
        reason: 'Koreksi terhadap transaksi sebelumnya.',
      );
    }

    // 4. Transfer antar rekening sendiri ("transfer 200rb dari BCA ke DANA")
    if (RegExp(
      r'\b(?:transfer|tf|pindah(?:in|kan)?|top\s*up|isi\s+saldo)\b.*\bdari\b.*\bke\b',
    ).hasMatch(lower)) {
      return FinancialInterpretation(
        kind: FinancialKind.internalTransfer,
        parsedAmount: amount,
        reason:
            'Transfer antar rekening sendiri belum memiliki tipe khusus; bukan pengeluaran konsumsi.',
      );
    }

    // 5. Utang / pinjaman ("pinjam uang dari Budi 100rb")
    if (RegExp(r'\b(?:pinjam|pinjem|ngutang|hutang|utang)\s+(?:uang|duit)?\s*(?:dari|ke)\b')
            .hasMatch(lower) &&
        !RegExp(r'\bbayar\s+(?:utang|hutang)\b').hasMatch(lower)) {
      final bool isLending = RegExp(
        r'\b(?:pinjam(?:in|kan)?|ngasih\s+pinjam)\s+ke\b',
      ).hasMatch(lower);
      return FinancialInterpretation(
        kind: isLending ? FinancialKind.receivable : FinancialKind.debt,
        parsedAmount: amount,
        reason: isLending
            ? 'Piutang (meminjamkan uang) bukan pengeluaran konsumsi.'
            : 'Uang pinjaman/utang bukan pendapatan biasa.',
      );
    }

    if (RegExp(r'\bbayar\s+(?:utang|hutang|cicilan)\b').hasMatch(lower)) {
      return FinancialInterpretation(
        kind: FinancialKind.debtPayment,
        parsedAmount: amount,
        suggestedCategory: 'Lainnya',
      );
    }

    if (RegExp(r'\b(?:refund|kembalian|pengembalian\s+dana|cashback)\b')
        .hasMatch(lower)) {
      return FinancialInterpretation(
        kind: FinancialKind.refund,
        parsedAmount: amount,
        suggestedCategory: 'Lainnya',
      );
    }

    if (RegExp(r'\b(?:nabung|tabung(?:an)?|sisih(?:in|kan))\b').hasMatch(lower)) {
      return FinancialInterpretation(
        kind: FinancialKind.savings,
        parsedAmount: amount,
        reason: 'Tabungan bukan pengeluaran konsumsi.',
      );
    }

    if (RegExp(r'\b(?:anggaran|budget|batas\s+pengeluaran|limit)\b')
        .hasMatch(lower)) {
      return FinancialInterpretation(
        kind: FinancialKind.budget,
        parsedAmount: amount,
        reason: 'Pengaturan anggaran, bukan transaksi.',
      );
    }

    // 6. Rencana pembelian / kewajiban yang BELUM terjadi
    final bool hasCompletedMarker = RegExp(
      r'\b(?:tadi|barusan|baru\s+saja|udah|sudah|dah|telah|kemarin|kmrn|semalam|tadi\s+malam|tadi\s+pagi|tadi\s+siang|tadi\s+sore|lunas|dibayar|terbayar)\b',
    ).hasMatch(lower);
    final bool hasFuturePlanMarker = RegExp(
      r'\b(?:besok|bsk|lusa|nanti|rencana|mau|pengen|ingin|bakal|akan|harus|perlu|wajib|jangan\s+lupa|ingetin|ingatkan|minggu\s+depan|bulan\s+depan)\b',
    ).hasMatch(lower);
    final bool hasPurchaseVerb = RegExp(
      r'\b(?:beli|bayar|belanja|jajan|transfer|tf|pesan|order|cekout|checkout)\b',
    ).hasMatch(lower);

    if (hasFuturePlanMarker && !hasCompletedMarker && hasPurchaseVerb) {
      return FinancialInterpretation(
        kind: FinancialKind.plannedExpense,
        parsedAmount: amount,
        reason:
            'Rencana pembelian atau kewajiban bayar di masa depan dicatat sebagai Tugas, bukan pengeluaran aktual.',
      );
    }

    // 7. Pemasukan aktual ("masuk" hanya jika terkait uang/dana/transfer, bukan "dosen masuk")
    if (RegExp(
      r'\b(?:dapat|dapet|terima|diterima|(?:uang|duit|dana|saldo|gaji|transfer)\s+masuk|pemasukan|gaji|gajian|kiriman|dikirim|uang\s+saku|beasiswa|bonus|freelance|honor|komisi|dikasih|diberi|(?:ibu|mama|ayah|bapak|ortu|orang\s+tua)\s+(?:transfer|tf|kirim))\b',
    ).hasMatch(lower)) {
      return FinancialInterpretation(
        kind: FinancialKind.income,
        parsedAmount: amount,
        suggestedCategory: _inferIncomeCategory(lower),
      );
    }

    // 8. Pengeluaran aktual
    final bool hasExpenseKeyword = RegExp(
      r'\b(?:beli|bayar|jajan|makan|minum|ngopi|kopi|nasi|bakso|mie|ayam|soto|warteg|gofood|grabfood|parkir|bensin|ojek|ojol|gojek|grab|angkot|bus|kereta|tiket|nonton|bioskop|spotify|netflix|game|pulsa|kuota|listrik|token|kos|kost|laundry|belanja|indomaret|alfamart|supermarket|buku|fotokopi|print|pengeluaran|keluar\s+uang|habis|abis)\b',
    ).hasMatch(lower);

    if (hasExpenseKeyword || amount != null) {
      // Hati-hati: tugas/jadwal/olahraga/acara masa depan tanpa nominal
      // (mis. "ambil laundry besok", "jumat besok ada acara jogging bersama orang kos")
      // BUKAN pengeluaran aktual.
      final bool isClearlyTask = RegExp(
        r'\b(?:tugas|tgs|praktikum|prak|laporan|kuis|quiz|ujian|uts|uas|skripsi|makalah|presentasi|rapat|meeting|kuliah|kelas|revisi|kerjain|kerjakan|kumpul|kumpulkan|belajar|grafkom|metopel|ambil|ingetin|ingatkan|bawa|jogging|lari|gym|olahraga|futsal|badminton|renang|sepeda|workout|acara|kegiatan|agenda|jadwal|nongkrong|ketemu|diskusi|seminar|workshop|lomba)\b',
      ).hasMatch(lower);
      if ((isClearlyTask || (hasFuturePlanMarker && !hasCompletedMarker)) &&
          amount == null) {
        return const FinancialInterpretation(kind: FinancialKind.none);
      }
      if (hasExpenseKeyword) {
        return FinancialInterpretation(
          kind: FinancialKind.expense,
          parsedAmount: amount,
          suggestedCategory: _inferExpenseCategory(lower),
        );
      }
    }

    return const FinancialInterpretation(kind: FinancialKind.none);
  }

  static String _inferIncomeCategory(String lower) {
    if (RegExp(r'\b(?:gaji|gajian|upah|honor)\b').hasMatch(lower)) {
      return 'Gaji';
    }
    if (RegExp(
      r'\b(?:kiriman|mama|ibu|ayah|bapak|ortu|orang\s+tua|uang\s+saku|beasiswa)\b',
    ).hasMatch(lower)) {
      return 'Kiriman';
    }
    if (RegExp(r'\b(?:freelance|proyek|project|klien|client|desain|ngajar)\b')
        .hasMatch(lower)) {
      return 'Freelance';
    }
    return 'Lainnya';
  }

  static String _inferExpenseCategory(String lower) {
    if (RegExp(
      r'\b(?:makan|minum|nasi|kopi|ngopi|bakso|mie|ayam|soto|warteg|kafe|cafe|gofood|grabfood|jajan|snack|roti|teh|susu|batagor|sate)\b',
    ).hasMatch(lower)) {
      return 'Makan & Minum';
    }
    if (RegExp(
      r'\b(?:parkir|bensin|ojek|ojol|gojek|grab|angkot|bus|kereta|mrt|krl|tol|transport)\b',
    ).hasMatch(lower)) {
      return 'Transport';
    }
    if (RegExp(
      r'\b(?:nonton|bioskop|spotify|netflix|youtube|game|steam|nongki|nongkrong|karaoke|konser|hiburan)\b',
    ).hasMatch(lower)) {
      return 'Hiburan';
    }
    if (RegExp(
      r'\b(?:belanja|indomaret|alfamart|supermarket|shopee|tokopedia|baju|sepatu|buku|alat\s+tulis|sabun|shampoo|skincare|hp|laptop)\b',
    ).hasMatch(lower)) {
      return 'Belanja';
    }
    return 'Lainnya';
  }
}
