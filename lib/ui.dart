import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'api.dart';

const bg = Color(0xff1b1c1f),
    surface = Color(0xff202020),
    fieldColor = Color(0xff232323),
    ink = Color(0xffeef0f8),
    muted = Color(0xffb2b6c3),
    accent = Color(0xff9a8cfa),
    strong = Color(0xff7566f1),
    positive = Color(0xff3ed9a2),
    negative = Color(0xfff2667f);
final _rupees = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);
String money(dynamic n) => _rupees.format(num.tryParse('$n') ?? 0);
String date(dynamic v, {bool long = false}) {
  final d = DateTime.tryParse('$v')?.toLocal();
  return d == null
      ? ''
      : (long ? DateFormat.yMMMMd() : DateFormat('d/M/yyyy')).format(d);
}

Widget title(String s, [double size = 24]) => Text(
  s,
  style: TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w600,
    letterSpacing: -.6,
  ),
);
Widget note(String s) => Text(s, style: const TextStyle(color: muted));
Widget art(String name, double size) => Image.asset(
  'assets/images/$name.png',
  width: size,
  height: size,
  fit: BoxFit.contain,
  color: name == 'wallet' || name == 'settlement' ? accent : null,
  cacheWidth: (size * 3).round(),
  excludeFromSemantics: true,
);
Widget panel(List<Widget> items, {double padding = 20}) => Material(
  color: surface,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: const BorderSide(color: Colors.white10),
  ),
  child: Padding(padding: EdgeInsets.all(padding), child: stacked(items)),
);
Widget stacked(List<Widget> items, {double gap = 12}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  spacing: gap,
  children: items,
);
Widget avatar(Json user) {
  final name = '${user['username'] ?? user['name'] ?? ''}';
  final photo = Uri.tryParse('${user['image'] ?? ''}');
  return CircleAvatar(
    backgroundColor: strong.withValues(alpha: .25),
    foregroundImage: photo?.scheme == 'https'
        ? NetworkImage(photo.toString())
        : null,
    child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase()),
  );
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  final RefreshCallback? onRefresh;
  const PageBody(this.children, {this.onRefresh, super.key});
  @override
  Widget build(BuildContext context) {
    final list = ListView(
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 64),
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: stacked(children, gap: 18),
          ),
        ),
      ],
    );
    return SafeArea(
      top: false,
      child: onRefresh == null
          ? list
          : RefreshIndicator(onRefresh: onRefresh!, child: list),
    );
  }
}

AppBar bar(String label, {List<Widget>? actions}) =>
    AppBar(title: Text(label), actions: actions);
void message(BuildContext c, String s) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));
Future<T?> push<T>(BuildContext c, Widget page) =>
    Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => page));

class FormSheet extends StatelessWidget {
  final String heading;
  final bool busy;
  final List<Widget> children;
  const FormSheet(this.heading, this.busy, this.children, {super.key});
  @override
  Widget build(BuildContext c) {
    final phone = MediaQuery.sizeOf(c).width < 640;
    return Dialog(
      alignment: phone ? Alignment.bottomCenter : Alignment.center,
      insetPadding: phone ? EdgeInsets.zero : const EdgeInsets.all(24),
      backgroundColor: surface,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Colors.white10),
        borderRadius: phone
            ? const BorderRadius.vertical(top: Radius.circular(24))
            : BorderRadius.circular(16),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: phone ? double.infinity : 560,
          maxHeight: MediaQuery.sizeOf(c).height * .92,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.all(phone ? 20 : 28),
            child: stacked([
              Row(
                children: [
                  Expanded(child: title(heading)),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: busy ? null : () => Navigator.pop(c),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              ...children,
            ], gap: 16),
          ),
        ),
      ),
    );
  }
}

class InputSpec {
  final String key, label, value;
  final bool secret, decimal;
  const InputSpec(
    this.key,
    this.label, {
    this.value = '',
    this.secret = false,
    this.decimal = false,
  });
}

class Entry extends StatefulWidget {
  final InputSpec spec;
  final ValueChanged<String> change;
  const Entry(this.spec, this.change, {super.key});
  @override
  State<Entry> createState() => _EntryState();
}

class _EntryState extends State<Entry> {
  bool reveal = false;
  @override
  Widget build(BuildContext c) {
    final s = widget.spec;
    return TextFormField(
      initialValue: s.value,
      obscureText: s.secret && !reveal,
      autocorrect: false,
      enableSuggestions: !s.secret,
      keyboardType: s.decimal
          ? const TextInputType.numberWithOptions(decimal: true)
          : s.key == 'email'
          ? TextInputType.emailAddress
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: s.label,
        suffixIcon: s.secret
            ? IconButton(
                tooltip: reveal ? 'Hide password' : 'Show password',
                onPressed: () => setState(() => reveal = !reveal),
                icon: Icon(reveal ? Icons.visibility_off : Icons.visibility),
              )
            : null,
      ),
      onChanged: widget.change,
    );
  }
}

Future<bool> formDialog(
  BuildContext context,
  String heading,
  List<InputSpec> fields,
  Future<void> Function(Map<String, String>) save, {
  String? detail,
  Widget? detailWidget,
  String button = 'Save',
  bool danger = false,
  String? secondaryLabel,
  Widget? secondaryIcon,
  Future<void> Function(Map<String, String>)? secondaryAction,
  ({String label, Future<bool> Function() confirm})? deleteAction,
}) async {
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _EditDialog(
          heading,
          fields,
          save,
          detail,
          detailWidget,
          button,
          danger,
          secondaryLabel,
          secondaryIcon,
          secondaryAction,
          deleteAction,
        ),
      ) ??
      false;
}

class _EditDialog extends StatefulWidget {
  final String heading, button;
  final List<InputSpec> fields;
  final Future<void> Function(Map<String, String>) save;
  final bool danger;
  final String? detail;
  final Widget? detailWidget;
  final String? secondaryLabel;
  final Widget? secondaryIcon;
  final Future<void> Function(Map<String, String>)? secondaryAction;
  final ({String label, Future<bool> Function() confirm})? deleteAction;
  const _EditDialog(
    this.heading,
    this.fields,
    this.save,
    this.detail,
    this.detailWidget,
    this.button,
    this.danger,
    this.secondaryLabel,
    this.secondaryIcon,
    this.secondaryAction,
    this.deleteAction,
  );
  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final values = {for (final s in widget.fields) s.key: s.value};
  String? error;
  bool busy = false;
  Future<void> submit({bool secondary = false, bool deleting = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (deleting) {
        final deleted = await widget.deleteAction!.confirm();
        if (deleted && mounted) Navigator.pop(context, true);
      } else if (secondary) {
        await widget.secondaryAction!(values);
      } else {
        await widget.save(values);
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => PopScope(
    canPop: !busy,
    child: FormSheet(widget.heading, busy, [
      if (widget.detail != null) note(widget.detail!),
      if (widget.detailWidget != null) widget.detailWidget!,
      for (final s in widget.fields) Entry(s, (v) => values[s.key] = v),
      if (error != null) Text(error!, style: const TextStyle(color: negative)),
      if (widget.secondaryLabel != null)
        OutlinedButton.icon(
          onPressed: busy || widget.secondaryAction == null
              ? null
              : () => submit(secondary: true),
          icon: widget.secondaryIcon,
          label: Text(widget.secondaryLabel!),
        ),
      FilledButton(
        style: widget.danger
            ? FilledButton.styleFrom(backgroundColor: const Color(0xffa9344f))
            : null,
        onPressed: busy ? null : submit,
        child: Text(busy ? 'Please wait…' : widget.button),
      ),
      if (widget.deleteAction case final action?)
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: negative),
          onPressed: busy ? null : () => submit(deleting: true),
          child: Text(action.label),
        ),
    ]),
  );
}

class DataView extends StatelessWidget {
  final Future<Json> data;
  final RefreshCallback retry;
  final Widget Function(Json) builder;
  const DataView(this.data, this.retry, this.builder, {super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: data,
    builder: (c, s) {
      if (s.connectionState != ConnectionState.done && !s.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (s.hasError) {
        return Material(
          color: bg,
          child: PageBody([
            note(s.error.toString()),
            OutlinedButton(onPressed: retry, child: const Text('Retry')),
          ], onRefresh: retry),
        );
      }
      return builder(s.requireData);
    },
  );
}
