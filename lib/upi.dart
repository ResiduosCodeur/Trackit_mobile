import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';

const _channel = MethodChannel('trackit/upi');

Future<void> payWithUpi(
  BuildContext context,
  String recipient,
  String name,
  int paise,
) async {
  final query = {
    'pa': recipient,
    'pn': name,
    'am': '${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}',
    'cu': 'INR',
  }.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
  var base = 'upi://pay';
  try {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final apps = await _channel.invokeMapMethod<String, String>('apps');
      if (apps == null || apps.isEmpty) {
        throw const ApiError('No supported UPI app is installed.');
      }
      if (!context.mounted) return;
      final selected = await showDialog<String>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: const Text('Choose a UPI app'),
          children: [
            for (final app in apps.entries)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, app.value),
                child: Text(app.key),
              ),
          ],
        ),
      );
      if (selected == null) return;
      base = selected;
    }
    await _channel.invokeMethod<void>('open', '$base?$query');
  } on PlatformException catch (e) {
    throw ApiError(e.message ?? 'Could not open the UPI app.');
  } on MissingPluginException {
    throw const ApiError('UPI payments require an Android phone or iPhone.');
  }
}
