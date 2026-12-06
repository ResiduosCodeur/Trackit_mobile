import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'ui.dart';
import 'expense.dart';
import 'settings.dart';
import 'upi.dart';

class GroupPage extends StatefulWidget {
  final TrackApi api;
  final int id;
  const GroupPage(this.api, this.id, {super.key});
  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  String query = '';
  int page = 1;
  bool simplified = false;
  final pref = const FlutterSecureStorage();
  String get prefKey => 'simplify.${widget.api.site.origin}.${widget.id}';
  late Future<Json> data = load();
  Timer? delay;
  final search = TextEditingController();
  void showLatest() {
    delay?.cancel();
    search.clear();
    query = '';
    page = 1;
    refresh();
  }

  @override
  void initState() {
    super.initState();
    pref.read(key: prefKey).then((v) {
      if (mounted && v == '1') setState(() => simplified = true);
    });
  }

  @override
  void dispose() {
    delay?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<Json> load() async => await widget.api.request(
    Uri(
      path: '/api/mobile/groups/${widget.id}',
      queryParameters: {'q': query, 'page': '$page'},
    ).toString(),
  );
  void refresh() {
    if (!mounted) return;
    setState(() {
      data = load();
    });
  }

  Future<void> edit(Json d, [Json? log]) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExpensePage(
        widget.api,
        widget.id,
        d['access']['userId'],
        rows(d['members']),
        expense: log,
      ),
    );
    if (ok == true && mounted) {
      showLatest();
    }
  }

  Future<void> settle(Json debt, int me, List<Json> members) async {
    final pay = debt['from']['userId'] == me;
    final other = debt[pay ? 'to' : 'from'];
    final recipient = members
        .where((m) => m['id'] == other['userId'])
        .firstOrNull;
    final upiId = recipient?['upi_id'] as String?;
    int amountInPaise(Map<String, String> values) {
      final amount = cents(values['amount']!) ?? 0;
      if (amount <= 0 || amount > 9999999999) {
        throw const ApiError(
          'Enter a positive amount up to ₹99,999,999.99 with at most two decimal places.',
        );
      }
      return amount;
    }

    final ok = await formDialog(
      context,
      'Settle up',
      [
        InputSpec(
          'amount',
          'Amount (₹)',
          value: (debt['amount'] as num).toStringAsFixed(2),
          decimal: true,
        ),
      ],
      (v) async {
        amountInPaise(v);
        await widget.api.request(
          '/api/settlements',
          method: 'POST',
          body: {
            'groupId': widget.id,
            (pay ? 'receiverId' : 'payerId'): other['userId'],
            'amount': v['amount'],
          },
        );
      },
      detail: pay
          ? (upiId == null || upiId.isEmpty
                ? "${other['name']} hasn’t added a UPI ID. You can still record a payment."
                : "Pay ${other['name']} at $upiId. After the payment succeeds, return here to record it.")
          : "Record a payment from ${other['name']}.",
      secondaryLabel: pay ? 'Pay with UPI app' : null,
      secondaryIcon: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Image.asset(
            'assets/images/upi.png',
            width: 46,
            height: 17,
            excludeFromSemantics: true,
          ),
        ),
      ),
      secondaryAction: pay && upiId != null && upiId.isNotEmpty
          ? (v) => payWithUpi(context, upiId, other['name'], amountInPaise(v))
          : null,
      button: 'Record payment',
    );
    if (ok && mounted) showLatest();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: bar('TrackIt'),
    body: DataView(data, refresh, (d) {
      final g = d['group'],
          me = d['access']['userId'] as int,
          debtList = rows(d[simplified ? 'simplifiedDebts' : 'debts']),
          logs = rows(d['logs']);
      return PageBody([
        Row(
          children: [
            Expanded(child: title(g['name'], 32)),
            IconButton(
              tooltip: 'Group settings',
              onPressed: () async {
                final left = await push<bool>(
                  c,
                  SettingsPage(widget.api, widget.id, d),
                );
                if (!c.mounted) return;
                if (left == true) {
                  Navigator.pop(c);
                } else {
                  refresh();
                }
              },
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        note(
          "Started by ${g['creator_name']} on ${date(g['created_at'], long: true)}",
        ),
        Row(
          children: [
            Expanded(child: title('Balances')),
            if (rows(d['debts']).isNotEmpty &&
                (simplified ||
                    rows(d['simplifiedDebts']).length <
                        rows(d['debts']).length))
              OutlinedButton.icon(
                onPressed: () async {
                  setState(() => simplified = !simplified);
                  await pref.write(key: prefKey, value: simplified ? '1' : '0');
                },
                icon: const Icon(Icons.swap_horiz, size: 18),
                label: Text(
                  simplified ? 'Show original debts' : 'Simplify debts',
                ),
              ),
          ],
        ),
        if (simplified)
          note('Showing the fewest payments that settle everyone up.'),
        if (debtList.isEmpty)
          panel([note("Everyone’s settled up. Nice and tidy.")]),
        for (final debt in debtList)
          panel([
            Row(
              children: [
                Expanded(
                  child: Text(
                    "${debt['from']['userId'] == me ? 'You owe' : '${debt['from']['name']} owes'} ${debt['to']['userId'] == me ? 'you' : debt['to']['name']}",
                  ),
                ),
                Text(
                  money(debt['amount']),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: debt['to']['userId'] == me
                        ? positive
                        : debt['from']['userId'] == me
                        ? negative
                        : muted,
                  ),
                ),
                if (debt['from']['userId'] == me ||
                    debt['to']['userId'] == me) ...[
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xffe3defe),
                      foregroundColor: const Color(0xff1b1740),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => settle(debt, me, rows(d['members'])),
                    child: const Text('Settle up'),
                  ),
                ],
              ],
            ),
          ], padding: 14),
        Row(
          children: [
            Expanded(child: title('Logs')),
            FilledButton.icon(
              onPressed: () => edit(d),
              icon: const Icon(Icons.add),
              label: const Text('Add expense'),
            ),
          ],
        ),
        TextFormField(
          controller: search,
          decoration: const InputDecoration(
            labelText: 'Search expenses by name',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) {
            delay?.cancel();
            delay = Timer(const Duration(milliseconds: 350), () {
              query = v.trim();
              page = 1;
              refresh();
            });
          },
        ),
        if (logs.isEmpty)
          note(
            query.isEmpty
                ? 'No expenses yet. Add the first one above.'
                : 'No expenses match your search.',
          ),
        for (final l in logs)
          panel([
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: art(
                l['kind'] == 'expense' ? 'wallet' : 'settlement',
                38,
              ),
              title: Text(
                l['kind'] == 'expense'
                    ? (l['description'] ?? 'Expense')
                    : "${l['payer_id'] == me ? 'You' : l['payer_name']} paid ${l['receiver_id'] == me ? 'you' : l['receiver_name']}",
              ),
              subtitle: Text(
                l['kind'] == 'expense'
                    ? "Paid by ${l['payer_id'] == me ? 'you' : l['payer_name']} · ${date(l['created_at'])}"
                    : "Settlement · ${date(l['created_at'])}",
              ),
              trailing: Text(
                money(l['amount']),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: l['kind'] == 'expense' ? ink : positive,
                ),
              ),
              onTap: l['kind'] == 'expense' ? () => edit(d, l) : null,
            ),
          ], padding: 12),
        if (page > 1 || d['hasNext'] == true)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: page > 1
                    ? () {
                        page--;
                        refresh();
                      }
                    : null,
                child: const Text('Previous'),
              ),
              Text('Page $page'),
              TextButton(
                onPressed: d['hasNext'] == true
                    ? () {
                        page++;
                        refresh();
                      }
                    : null,
                child: const Text('Next'),
              ),
            ],
          ),
      ]);
    }),
  );
}
