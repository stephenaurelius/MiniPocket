import 'models.dart';

/// A money movement detected from a bank notification, waiting for review.
class PendingNotif {
  const PendingNotif({
    required this.id,
    required this.type,
    required this.amount,
    required this.note,
    required this.time,
  });
  final String id;
  final TxType type;
  final double amount;
  final String note;
  final DateTime time;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.index,
        'amount': amount,
        'note': note,
        'time': time.millisecondsSinceEpoch,
      };

  factory PendingNotif.fromJson(Map<String, dynamic> m) => PendingNotif(
        id: m['id'] as String,
        type: TxType.values[m['type'] as int],
        amount: (m['amount'] as num).toDouble(),
        note: m['note'] as String,
        time: DateTime.fromMillisecondsSinceEpoch(m['time'] as int),
      );
}

final _amountRe = RegExp(r'(?:Rp|IDR)\.?\s*([0-9][0-9.,]*)', caseSensitive: false);
final _incomeRe = RegExp(
    r'pemasukan|dana masuk|uang masuk|transfer masuk|menerima|diterima|terima dana|kredit|credit|received|incoming|setoran|\bmasuk\b|\bcr\b',
    caseSensitive: false);
final _expenseRe = RegExp(
    r'pengeluaran|keluar|pembayaran|bayar|debit|belanja|pembelian|transaksi|tarik tunai|top.?up|payment|purchase|transfer berhasil|berhasil dikirim|kirim|qris|\bdb\b',
    caseSensitive: false);
final _ignoreRe = RegExp(r'\botp\b|kode (verifikasi|rahasia)|password|promo|cashback|diskon', caseSensitive: false);

/// Parses Indonesian ("1.500.000,00") and English ("1,500,000.00") amounts.
double? parseBankAmount(String raw) {
  var s = raw.trim().replaceAll(RegExp(r'[.,]+$'), '');
  if (s.isEmpty) return null;
  if (RegExp(r'^\d{1,3}(\.\d{3})+(,\d{1,2})?$').hasMatch(s)) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d{1,2})?$').hasMatch(s)) {
    s = s.replaceAll(',', '');
  } else if (RegExp(r'^\d+,\d{1,2}$').hasMatch(s)) {
    s = s.replaceAll(',', '.');
  } else if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(s)) {
    return null;
  }
  final v = double.tryParse(s);
  return v == null || v <= 0 ? null : v;
}

/// Returns null when the notification isn't a money movement.
PendingNotif? parseBankNotification(String id, String title, String text, DateTime time) {
  final body = '$title\n$text';
  if (_ignoreRe.hasMatch(body) && !_incomeRe.hasMatch(body) && !_expenseRe.hasMatch(body)) return null;
  if (RegExp(r'\botp\b', caseSensitive: false).hasMatch(body)) return null;
  final m = _amountRe.firstMatch(body);
  if (m == null) return null;
  final amount = parseBankAmount(m.group(1)!);
  if (amount == null) return null;
  final TxType type;
  if (_incomeRe.hasMatch(body)) {
    type = TxType.income;
  } else if (_expenseRe.hasMatch(body)) {
    type = TxType.expense;
  } else {
    return null;
  }
  var note = text.trim().isEmpty ? title.trim() : text.trim();
  note = note.replaceFirst(RegExp(r'^Financial Diary:\s*', caseSensitive: false), '');
  note = note.replaceAll(RegExp(r'\s+'), ' ');
  if (note.length > 90) note = '${note.substring(0, 90)}...';
  return PendingNotif(id: id, type: type, amount: amount, note: note, time: time);
}
