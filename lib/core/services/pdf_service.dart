import '../payroll.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../../models/worker.dart';
import '../../models/attendance.dart';
import '../../models/payment.dart';

enum BusinessReport {
  attendance(
      'Master attendance report', 'Work days and wages for the whole team'),
  monthly('Monthly wage summary', 'Earnings and payments this month'),
  reconciliation('Payment reconciliation',
      'All-time earned, paid and outstanding amounts');

  const BusinessReport(this.label, this.description);
  final String label, description;
}

class PdfService {
  static List<List<String>> rows(BusinessReport type, List<Worker> workers,
      List<Attendance> days, List<Payment> payments, DateTime now) {
    final period = type == BusinessReport.monthly ? now : null;
    return workers.map((worker) {
      final sums = WageTotals.forWorker(worker, days, payments, month: period);
      final work = days.where((d) =>
          d.workerId == worker.id &&
          (period == null || sameMonth(d.date, period)));
      return [
        worker.name,
        if (type != BusinessReport.reconciliation) ...[
          work
              .where((a) => a.status == AttendanceStatus.present)
              .length
              .toString(),
          work
              .where((a) => a.status == AttendanceStatus.halfDay)
              .length
              .toString(),
          work
              .where((a) => a.status == AttendanceStatus.absent)
              .length
              .toString(),
        ],
        sums.earned.toStringAsFixed(2),
        sums.paid.toStringAsFixed(2),
        sums.balance.toStringAsFixed(2)
      ];
    }).toList();
  }

  static Future<void> businessReport(BusinessReport type, List<Worker> workers,
      List<Attendance> days, List<Payment> payments) async {
    final now = DateTime.now();
    final pdf = pw.Document();
    final monthly = type == BusinessReport.monthly;
    final period = monthly ? DateFormat('MMMM yyyy').format(now) : 'All dates';
    pdf.addPage(pw.MultiPage(
        build: (_) => [
              pw.Header(level: 0, child: pw.Text('WageFlow - ${type.label}')),
              pw.Text('$period | Amounts in INR'),
              if (days.any((a) => a.needsReview))
                pw.Text('Provisional - conflicting attendance needs review.'),
              pw.SizedBox(height: 16),
              pw.TableHelper.fromTextArray(headers: [
                'Worker',
                if (type != BusinessReport.reconciliation) ...[
                  'Full',
                  'Half',
                  'Absent'
                ],
                'Earned',
                'Paid',
                monthly ? 'Net change' : 'Balance'
              ], data: rows(type, workers, days, payments, now)),
            ]));
    await Printing.layoutPdf(onLayout: (_) => pdf.save(), name: type.label);
  }

  static List<Attendance> recentDays(List<Attendance> days, DateTime now) {
    final start = DateTime(now.year, now.month, now.day - 29);
    return days
        .where((a) =>
            !dayOf(a.date).isBefore(start) &&
            !dayOf(a.date).isAfter(dayOf(now)))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  static Future<void> shareWorkerReport(
    Worker worker,
    List<Attendance> attendance,
    List<Payment> payments,
  ) async {
    final pdf = pw.Document();

    final totalEarned =
        attendance.fold(0.0, (sum, dynamic item) => sum + item.calculatedWage);
    final totalPaid =
        payments.fold(0.0, (sum, dynamic item) => sum + item.amount);
    final pending = totalEarned - totalPaid;

    pdf.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Header(
              level: 0, child: pw.Text('WageFlow Pro - Worker Statement')),
          pw.SizedBox(height: 20),
          pw.Text('Worker Name: ${worker.name}'),
          pw.Text('Phone: ${worker.phone ?? '-'}'),
          pw.Text(
              'Report Date: ${DateFormat('dd MMM yyyy').format(DateTime.now())}'),
          pw.Divider(),
          pw.SizedBox(height: 20),
          if (attendance.any((a) => a.needsReview))
            pw.Text('Provisional - conflicting attendance needs review.'),
          pw.Text('Financial Summary (all dates)',
              style:
                  pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 18)),
          pw.SizedBox(height: 10),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Total Earned:'),
              pw.Text('Rs. ${totalEarned.toStringAsFixed(2)}'),
            ],
          ),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Total Paid:'),
              pw.Text('Rs. ${totalPaid.toStringAsFixed(2)}'),
            ],
          ),
          pw.Divider(),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Balance Pending:',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text('Rs. ${pending.toStringAsFixed(2)}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.SizedBox(height: 40),
          pw.Text('Attendance Log (Last 30 Days)',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.TableHelper.fromTextArray(
            context: context,
            data: <List<dynamic>>[
              <String>['Date', 'Status', 'Wage'],
              ...recentDays(attendance, DateTime.now()).map((dynamic a) {
                return <String>[
                  DateFormat('dd/MM/yyyy').format(a.date),
                  a.status.name.toUpperCase(),
                  'Rs. ${a.calculatedWage.toStringAsFixed(2)}'
                ];
              }),
            ],
          ),
        ],
      ),
    );

    final bytes = await pdf.save();

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
      name: '${worker.name}_Report',
    );
  }
}
