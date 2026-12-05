import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'ui.dart';

int? cents(String text) {
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text)) return null;
  final parts = text.split('.');
  final whole = int.tryParse(parts.first);
  if (whole == null || whole > 999999999999) return null;
  return whole * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
}

class ExpensePage extends StatefulWidget {
  final TrackApi api;
  final int groupId, viewer;
  final List<Json> members;
  final Json? expense;
  const ExpensePage(
    this.api,
    this.groupId,
    this.viewer,
    this.members, {
    this.expense,
    super.key,
  });
  @override
  State<ExpensePage> createState() => _ExpensePageState();
}

class _ExpensePageState extends State<ExpensePage> {
  late final expense = widget.expense;
  late String description = expense?['description'] ?? '',
      amount = expense?['amount']?.toString() ?? '';
  late int? payer = expense == null ? widget.viewer : expense!['payer_id'];
  late String split = expense?['split']['splitType'] ?? 'equal';
  late final excluded = Set<int>.from(
    expense?['split']['excludedUserIds'] ?? [],
  );
  late final amounts = Map<String, String>.from(
    expense?['split']['customAmounts'] ?? {},
  );
  bool busy = false;
  String? error;
  String get endpoint =>
      '/api/groups/${widget.groupId}/expenses${expense == null ? '' : '/${expense!['id']}'}';
  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final total = cents(amount);
      if (description.trim().isEmpty) {
        throw const ApiError('Enter an expense description.');
      }
      if (total == null || total <= 0) {
        throw const ApiError(
          'Enter a positive amount with up to two decimal places.',
        );
      }
      if (!widget.members.any((m) => m['id'] == payer)) {
        throw const ApiError('Choose who paid.');
      }
      if (split == 'equal-except' &&
          widget.members.every((m) => excluded.contains(m['id']))) {
        throw const ApiError('At least one member must share the expense.');
      }
      int sum = 0;
      for (final m in widget.members) {
        final raw = amounts["${m['id']}"] ?? '';
        final n = raw.isEmpty ? 0 : cents(raw);
        if (split == 'custom' && n == null) {
          throw const ApiError('Enter valid amounts for every member.');
        }
        sum += n ?? 0;
      }
      if (split == 'custom' && sum != total) {
        throw const ApiError('Custom split amounts must equal the total.');
      }
      await widget.api.request(
        endpoint,
        method: expense == null ? 'POST' : 'PUT',
        body: {
          'description': description.trim(),
          'amount': amount,
          'paidByUserId': payer,
          'splitType': split,
          'excludedUserIds': excluded.toList(),
          'customSplits': [
            for (final m in widget.members)
              {
                'userId': m['id'],
                'amount': (amounts["${m['id']}"] ?? '').isEmpty
                    ? '0'
                    : amounts["${m['id']}"],
              },
          ],
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove() async {
    final ok = await formDialog(
      context,
      'Delete expense?',
      [],
      (_) async {
        await widget.api.request(endpoint, method: 'DELETE');
      },
      button: 'Delete expense',
      danger: true,
      detail: 'This removes the expense and updates everyone’s balance.',
    );
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext c) => PopScope(
    canPop: !busy,
    child: FormSheet(expense == null ? 'Add expense' : 'Edit expense', busy, [
      Entry(
        InputSpec('description', 'Description', value: description),
        (v) => description = v,
      ),
      Entry(
        InputSpec('amount', 'Amount (₹)', value: amount, decimal: true),
        (v) => amount = v,
      ),
      DropdownButtonFormField<String>(
        initialValue: split,
        decoration: const InputDecoration(labelText: 'Split type'),
        items: [
          for (final s in [
            ('equal', 'Equally among all'),
            ('custom', 'Custom split'),
            ('equal-except', 'Equally except…'),
          ])
            DropdownMenuItem(value: s.$1, child: Text(s.$2)),
        ],
        onChanged: (v) => setState(() => split = v!),
      ),
      DropdownButtonFormField<int>(
        initialValue: widget.members.any((m) => m['id'] == payer)
            ? payer
            : null,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Paid by'),
        items: [
          for (final m in widget.members)
            DropdownMenuItem<int>(
              value: m['id'],
              child: Text(
                "${m['name']} (${m['email']})",
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (v) => setState(() => payer = v),
      ),
      if (split == 'equal-except') ...[
        title('Exclude members', 18),
        for (final m in widget.members)
          CheckboxListTile(
            title: Text(m['name']),
            value: excluded.contains(m['id']),
            onChanged: (v) => setState(() {
              if (v == true) {
                excluded.add(m['id']);
              } else {
                excluded.remove(m['id']);
              }
            }),
          ),
      ],
      if (split == 'custom') ...[
        title('Amount owed by each member', 18),
        for (final m in widget.members)
          Entry(
            InputSpec(
              "${m['id']}",
              m['name'],
              value: amounts["${m['id']}"] ?? '',
              decimal: true,
            ),
            (v) => amounts["${m['id']}"] = v,
            key: ValueKey(m['id']),
          ),
      ],
      if (error != null) Text(error!, style: const TextStyle(color: negative)),
      FilledButton(
        onPressed: busy ? null : save,
        child: Text(
          busy
              ? 'Saving…'
              : expense == null
              ? 'Add expense'
              : 'Save changes',
        ),
      ),
      if (expense != null)
        TextButton(
          onPressed: busy ? null : remove,
          child: const Text(
            'Delete expense',
            style: TextStyle(color: negative),
          ),
        ),
    ]),
  );
}
