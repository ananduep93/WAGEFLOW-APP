import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/payroll.dart';
import '../../core/providers/firebase_provider.dart';
import '../../core/theme/flow_ui.dart';
import '../../models/material_expense.dart';
import '../../models/project.dart';

Future<void> editSiteCost(BuildContext context, Project site,
        {MaterialExpense? expense, bool contract = false}) =>
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) =>
            _Editor(site: site, original: expense, contract: contract));

class _Editor extends ConsumerStatefulWidget {
  final Project site;
  final MaterialExpense? original;
  final bool contract;
  const _Editor({required this.site, this.original, required this.contract});
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final form = GlobalKey<FormState>();
  final id = const Uuid().v4();
  late DateTime date = widget.original?.date ?? dayOf(DateTime.now());
  late final item = TextEditingController(text: widget.original?.item);
  late final noteField = TextEditingController(text: widget.original?.note);
  late final amount = TextEditingController(
      text: (widget.contract
              ? widget.site.contractAmount
              : widget.original?.amount)
          ?.toStringAsFixed(2));
  bool busy = false;
  String? error;
  @override
  void dispose() {
    item.dispose();
    noteField.dispose();
    amount.dispose();
    super.dispose();
  }

  Future<void> submit({bool remove = false}) async {
    if (busy) return;
    final original = widget.original;
    if (remove) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Delete expense?'),
                  content: Text(
                      'Remove ${original!.item} (${money(original.amount)}) from ${widget.site.name}?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: TextButton.styleFrom(foregroundColor: rose),
                        child: const Text('Delete'))
                  ]));
      if (!mounted || confirmed != true) return;
    } else if (!form.currentState!.validate()) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final service = ref.read(firebaseServiceProvider);
    try {
      if (remove) {
        await service.deleteMaterialExpense(original!);
      } else {
        final value = positiveAmount(amount.text)!;
        if (widget.contract) {
          await service.updateContract(widget.site.id, value);
        } else {
          await service.saveMaterialExpense(MaterialExpense(
              id: original?.id ?? id,
              revision: original?.revision ?? 0,
              projectId: widget.site.id,
              item: item.text.trim(),
              note: noteField.text.trim(),
              date: date,
              amountPaise: (value * 100).round()));
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(widget.contract
              ? 'Contract updated'
              : remove
                  ? 'Expense removed'
                  : 'Expense saved')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is StateError
              ? e.message
              : 'Could not save. Check your connection and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final contract = widget.contract;
    final editing = widget.original != null;
    return SafeArea(
        top: false,
        child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                22, 0, 22, MediaQuery.viewInsetsOf(context).bottom + 20),
            child: Form(
                key: form,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(
                                contract
                                    ? 'Contract amount'
                                    : editing
                                        ? 'Edit material expense'
                                        : 'Add material expense',
                                style: face(21))),
                        if (editing)
                          IconButton(
                              tooltip: 'Delete expense',
                              onPressed:
                                  busy ? null : () => submit(remove: true),
                              icon: const Icon(Icons.delete_outline_rounded,
                                  color: rose))
                      ]),
                      Text(widget.site.name, style: note(15)),
                      gap,
                      if (!contract) ...[
                        TextFormField(
                            controller: item,
                            enabled: !busy,
                            maxLength: 80,
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                                labelText: 'Material',
                                hintText: 'Cement, sand, steel…',
                                counterText: '',
                                prefixIcon: Icon(Icons.inventory_2_outlined)),
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Enter the material name'
                                : null),
                        gap
                      ],
                      TextFormField(
                          controller: amount,
                          enabled: !busy,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                              labelText:
                                  contract ? 'Contract value' : 'Total cost',
                              prefixIcon:
                                  const Icon(Icons.currency_rupee_rounded)),
                          validator: (s) {
                            final value = positiveAmount(s ?? '');
                            if (value == null || value > 999999999999.99) {
                              return 'Enter a positive amount with up to 2 decimal places';
                            }
                            return null;
                          }),
                      if (!contract) ...[
                        gap,
                        InkWell(
                            onTap: busy
                                ? null
                                : () async {
                                    FocusScope.of(context).unfocus();
                                    final next = await showDatePicker(
                                        context: context,
                                        initialDate: date,
                                        firstDate: DateTime(1900),
                                        lastDate: DateTime.now());
                                    if (next != null && mounted) {
                                      setState(() => date = next);
                                    }
                                  },
                            child: InputDecorator(
                                decoration: const InputDecoration(
                                    labelText: 'Purchase date',
                                    prefixIcon:
                                        Icon(Icons.calendar_month_outlined),
                                    suffixIcon: Icon(Icons.expand_more)),
                                child:
                                    Text(DateFormat('d MMMM y').format(date)))),
                        gap,
                        TextFormField(
                            controller: noteField,
                            enabled: !busy,
                            maxLength: 200,
                            maxLines: 2,
                            decoration: const InputDecoration(
                                labelText: 'Note (optional)',
                                hintText: 'Quantity, supplier or bill number',
                                counterText: ''))
                      ],
                      if (error != null) ...[
                        gap,
                        Text(error!, style: note(14, rose))
                      ],
                      gap,
                      ElevatedButton(
                          onPressed: busy ? null : () => submit(),
                          child: Text(busy
                              ? 'Saving…'
                              : contract
                                  ? 'Save contract'
                                  : editing
                                      ? 'Save changes'
                                      : 'Save expense'))
                    ]))));
  }
}
