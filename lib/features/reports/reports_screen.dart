import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/firebase_provider.dart';
import '../../core/services/pdf_service.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workers = ref.watch(workersStreamProvider);
    final days = ref.watch(allAttendanceStreamProvider);
    final paid = ref.watch(paymentsStreamProvider);
    final loading = [workers, days, paid].any((v) => !v.hasValue);
    final failed = [workers, days, paid].any((v) => v.hasError);
    return Scaffold(
        appBar: AppBar(title: const Text('Business reports')),
        body: failed
            ? const Center(child: Text('Could not load report data.'))
            : loading
                ? const Center(child: CircularProgressIndicator())
                : workers.requireValue.isEmpty
                    ? const Center(
                        child: Text('Add workers to create a report.'))
                    : ListView(padding: const EdgeInsets.all(16), children: [
                        if (days.requireValue.any((a) => a.needsReview))
                          const Text(
                              'Check conflicting attendance in worker details before finalizing wages.'),
                        for (final report in BusinessReport.values)
                          Card(
                              child: ListTile(
                                  title: Text(report.label),
                                  subtitle: Text(report.description),
                                  trailing: const Icon(Icons.picture_as_pdf),
                                  onTap: () async {
                                    try {
                                      await PdfService.businessReport(
                                          report,
                                          workers.requireValue,
                                          days.requireValue,
                                          paid.requireValue);
                                    } catch (_) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(const SnackBar(
                                                content: Text(
                                                    'Could not create PDF.')));
                                      }
                                    }
                                  }))
                      ]));
  }
}
