import '../models/attendance.dart';
import '../models/payment.dart';
import '../models/worker.dart';
import 'package:intl/intl.dart';

/// Attendance is a calendar date, even for older UTC entries from TableCalendar.
DateTime dayOf(DateTime value) => DateTime(value.year, value.month, value.day);
String attendanceId(String workerId, DateTime date) =>
    '${workerId}_${dayOf(date).toIso8601String().substring(0, 10)}';

bool sameMonth(DateTime value, DateTime month) =>
    value.year == month.year && value.month == month.month;

double? positiveAmount(String raw) {
  final s = raw.trim();
  if (!RegExp(r'^(?:[0-9]+(?:\.[0-9]{1,2})?|\.[0-9]{1,2})$').hasMatch(s)) {
    return null;
  }
  final amount = double.tryParse(s);
  return amount != null && amount.isFinite && amount > 0 ? amount : null;
}

String money(num amount) =>
    '₹${NumberFormat('#,##,##0.##', 'en_IN').format(amount)}';

/// New entries supersede legacy UUIDs without deleting the original documents.
/// For conflicting legacy entries the owner must confirm the correct day.
List<Attendance> dailyRecords(Iterable<Attendance> records) {
  final days = <String, Attendance>{};
  for (final a in records) {
    final key = attendanceId(a.workerId, a.date);
    final old = days[key];
    if (old == null || a.id == key) {
      days[key] = a;
      continue;
    }
    if (old.id == key) continue;
    final pick = a.id.compareTo(old.id) > 0 ? a : old;
    days[key] = Attendance(
        id: pick.id,
        workerId: pick.workerId,
        date: pick.date,
        status: pick.status,
        calculatedWage: pick.calculatedWage,
        businessId: pick.businessId,
        projectId: pick.projectId,
        needsReview: true);
  }
  return days.values.toList();
}

class WageTotals {
  final double earned, paid;
  double get balance => earned - paid;
  const WageTotals(this.earned, this.paid);
  factory WageTotals.forWorker(
      Worker worker, Iterable<Attendance> days, Iterable<Payment> payments,
      {DateTime? month}) {
    bool include(String id, DateTime d) =>
        worker.id == id && (month == null || sameMonth(d, month));
    return WageTotals(
        days
            .where((a) => include(a.workerId, a.date))
            .fold<double>(0, (s, a) => s + a.calculatedWage),
        payments
            .where((p) => include(p.workerId, p.date.toLocal()))
            .fold<double>(0, (s, p) => s + p.amount));
  }
}
