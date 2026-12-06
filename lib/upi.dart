import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

class UpiIdRow extends StatelessWidget {
  final String upiId;
  const UpiIdRow(this.upiId, {super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: SelectableText(upiId)),
      IconButton(
        tooltip: 'Copy UPI ID',
        icon: const Icon(Icons.copy),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: upiId));
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('UPI ID copied')));
          }
        },
      ),
    ],
  );
}

String upiQrPayload(String recipient, String name, String amount) {
  final query = {
    'pa': recipient,
    'pn': name,
    'am': amount,
    'cu': 'INR',
  }.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
  return 'upi://pay?$query';
}

Future<void> showUpiQr(
  BuildContext context,
  String recipient,
  String name,
  int paise,
) async {
  final amount = '${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}';
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text('Pay $name'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 240,
            child: QrImageView(
              data: upiQrPayload(recipient, name, amount),
              padding: const EdgeInsets.all(24),
              backgroundColor: Colors.white,
              semanticsLabel: 'UPI payment QR code for $recipient',
            ),
          ),
          Text(recipient),
          Text('₹$amount'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
