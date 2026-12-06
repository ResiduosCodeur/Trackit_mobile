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
  Future<void> refresh() async {
    if (!mounted) return;
    setState(() {
      data = load();
    });
    await data.then<void>((_) {}, onError: (Object _) {});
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

  int amountInPaise(Map<String, String> values) {
    final amount = cents(values['amount']!) ?? 0;
    if (amount <= 0 || amount > 9999999999) {
      throw const ApiError(
        'Enter a positive amount up to ₹99,999,999.99 with at most two decimal places.',
      );
    }
    return amount;
  }

  Future<void> editSettlement(Json log) async {
    final endpoint = "/api/groups/${widget.id}/settlements/${log['id']}";
    final ok = await formDialog(
      context,
      'Edit settlement',
      [
        InputSpec(
          'amount',
          'Amount (₹)',
          value: log['amount'].toString(),
          decimal: true,
        ),
      ],
      (values) async {
        amountInPaise(values);
        await widget.api.request(
          endpoint,
          method: 'PATCH',
          body: {'amount': values['amount']},
        );
      },
      detail:
          "${log['payer_name']} paid ${log['receiver_name']} · ${date(log['created_at'])}",
      button: 'Save changes',
      deleteAction: (
        label: 'Delete settlement',
        confirm: () => formDialog(
          context,
          'Delete settlement?',
          [],
          (_) async {
            await widget.api.request(endpoint, method: 'DELETE');
          },
          detail:
              "Remove the ${money(log['amount'])} payment from ${log['payer_name']} "
              "to ${log['receiver_name']} recorded on ${date(log['created_at'])}? "
              "This updates the balances. Any money transferred stays with the recipient.",
          button: 'Delete settlement',
          danger: true,
        ),
      ),
    );
    if (ok && mounted) showLatest();
  }

  Future<void> settle(Json debt, int me, List<Json> members) async {
    final pay = debt['from']['userId'] == me;
    final other = debt[pay ? 'to' : 'from'];
    final receiver = debt['to'];
    final recipient = members
        .where((m) => m['id'] == receiver['userId'])
        .firstOrNull;
    final upiId = (recipient?['upi_id'] as String?)?.trim();
    final hasUpi = upiId != null && upiId.isNotEmpty;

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
          ? (!hasUpi
                ? "${other['name']} hasn’t added a UPI ID. You can still record a payment."
                : "Pay ${other['name']}, then record the completed payment.")
          : hasUpi
          ? "Show your QR code to ${other['name']}, then record the payment once received."
          : "Add your UPI ID in Profile to generate a QR code. You can still record a payment from ${other['name']}.",
      detailWidget: hasUpi ? UpiIdRow(upiId) : null,
      secondaryLabel: hasUpi ? 'Generate QR code' : null,
      secondaryIcon: const Icon(Icons.qr_code),
      secondaryAction: hasUpi
          ? (v) => showUpiQr(context, upiId, receiver['name'], amountInPaise(v))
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
              onTap: l['kind'] == 'expense'
                  ? () => edit(d, l)
                  : l['kind'] == 'settlement' &&
                        (l['payer_id'] == me || l['receiver_id'] == me)
                  ? () => editSettlement(l)
                  : null,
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
      ], onRefresh: refresh);
    }),
  );
}
