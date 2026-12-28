import '../../core/theme/flow_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/providers/firebase_provider.dart';
import '../../models/advance_request.dart';
import '../../core/payroll.dart';

class AdvanceRequestsScreen extends ConsumerStatefulWidget {
  const AdvanceRequestsScreen({super.key});

  @override
  ConsumerState<AdvanceRequestsScreen> createState() => _AdvanceRequestsState();
}

class _AdvanceRequestsState extends ConsumerState<AdvanceRequestsScreen> {
  final _busy = <String>{};

  bool history = false;
  @override
  Widget build(BuildContext context) =>
      ref.watch(ownerAdvanceRequestsProvider).when(
          data: (list) {
            final pending =
                list.where((r) => r.status == AdvanceStatus.pending);
            final visible = list
                .where((r) => (r.status != AdvanceStatus.pending) == history)
                .toList()
              ..sort((a, b) => b.date.compareTo(a.date));
            return ListView(padding: gutter, children: [
              PageIntro('Advance requests',
                  '${pending.length} pending · ${money(pending.fold<double>(0, (sum, r) => sum + r.amount))} requested'),
              Wrap(spacing: 10, children: [
                for (final item in [(false, 'Pending'), (true, 'Reviewed')])
                  ChoiceChip(
                      label: Text(item.$2),
                      selected: history == item.$1,
                      onSelected: (_) => setState(() => history = item.$1),
                      showCheckmark: false,
                      selectedColor: soft,
                      side: BorderSide(color: history == item.$1 ? teal : line))
              ]),
              gap,
              if (visible.isEmpty)
                EmptyPanel(
                    Icons.inbox_outlined,
                    history ? 'No reviews yet' : 'All caught up',
                    history
                        ? 'Approved and rejected requests appear here.'
                        : 'No advances are waiting for approval.'),
              for (final r in visible)
                Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          Row(children: [
                            FaceTile(r.workerName),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(r.workerName, style: face(17)),
                                  Text(
                                      DateFormat('d MMM y, h:mm a')
                                          .format(r.date.toLocal()),
                                      style: note(12))
                                ])),
                            Flexible(
                                child: Text(money(r.amount),
                                    style: face(20, color: teal)))
                          ]),
                          if (r.note?.isNotEmpty == true) ...[
                            gap,
                            Text(r.note!, style: note(15, ink))
                          ],
                          gap,
                          if (history)
                            Align(
                                alignment: Alignment.centerLeft,
                                child: Flag(r.status.name.toUpperCase(),
                                    color: r.status == AdvanceStatus.approved
                                        ? teal
                                        : rose))
                          else
                            Row(children: [
                              Expanded(
                                  child: OutlinedButton(
                                      onPressed: _busy.contains(r.id)
                                          ? null
                                          : () => _handleStatusUpdate(
                                              r, AdvanceStatus.rejected),
                                      style: OutlinedButton.styleFrom(
                                          foregroundColor: rose),
                                      child: const Text('Reject'))),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: ElevatedButton(
                                      onPressed: _busy.contains(r.id)
                                          ? null
                                          : () => _handleStatusUpdate(
                                              r, AdvanceStatus.approved),
                                      child: const Text('Approve')))
                            ])
                        ])))
            ]);
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')));
  Future<void> _handleStatusUpdate(
      AdvanceRequest request, AdvanceStatus status) async {
    if (!_busy.add(request.id)) return;
    setState(() {});
    try {
      if (status == AdvanceStatus.approved) {
        final paid = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('Confirm cash payment'),
                    content: Text(
                        'Record ${money(request.amount)} paid in cash to ${request.workerName}? This records the handover and does not transfer funds.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel')),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Confirm payment'))
                    ]));
        if (paid != true || !mounted) return;
      }
      await ref
          .read(firebaseServiceProvider)
          .updateAdvanceStatus(request.id, status);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not process advance. $e')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }
}
