import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trackit_mobile2/api.dart';
import 'package:trackit_mobile2/group.dart';

class LedgerApi extends TrackApi {
  LedgerApi({this.viewer = 1}) : super(Uri.parse('https://example.org'));
  final int viewer;
  final logs = <Json>[];
  final from = {'userId': 2, 'name': 'Mia'};
  final to = {'userId': 1, 'name': 'Sam'};
  bool settled = false;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Json? body,
    bool form = false,
  }) async {
    if (method == 'POST') {
      settled = path == '/api/settlements';
      logs.insert(0, {
        'kind': settled ? 'settlement' : 'expense',
        'id': logs.length + 1,
        'amount': body!['amount'],
        'description': body['description'],
        'created_at': '2026-12-05',
        'payer_id': settled ? 2 : 1,
        'payer_name': settled ? 'Mia' : 'Sam',
        'receiver_id': 1,
        'receiver_name': 'Sam',
      });
      return {'success': true};
    }
    final debts = [
      if (!settled) {'from': from, 'to': to, 'amount': 5},
    ];
    return {
      'group': {
        'name': 'Trip',
        'created_at': '2026-12-05',
        'creator_name': 'Sam',
      },
      'access': {'userId': viewer},
      'members': [
        {
          'id': 1,
          'name': 'Sam',
          'email': 'sam@example.org',
          'upi_id': 'sam@bank',
        },
      ],
      'debts': debts,
      'simplifiedDebts': debts,
      'logs': [...logs],
      'hasNext': false,
    };
  }
}

void main() {
  testWidgets(
    'UPI uses the creditor and edited amount until explicitly recorded',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = LedgerApi(viewer: 2);
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('trackit/upi');
      Uri? opened;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'open');
        opened = Uri.parse(call.arguments as String);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(MaterialApp(home: GroupPage(api, 1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settle up'));
      await tester.pumpAndSettle();
      expect(find.text('5.00'), findsOneWidget);
      final amount = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(amount, '2.5');
      await tester.tap(find.text('Pay with UPI app'));
      await tester.pumpAndSettle();
      expect(opened?.scheme, 'upi');
      expect(opened?.host, 'pay');
      expect(opened?.queryParameters, {
        'pa': 'sam@bank',
        'pn': 'Sam',
        'am': '2.50',
        'cu': 'INR',
      });
      expect(api.logs, isEmpty);
      await tester.tap(find.text('Record payment'));
      await tester.pumpAndSettle();
      expect(api.logs.single['amount'], '2.5');
    },
  );

  testWidgets('saved expense and settlement refresh the open group', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: GroupPage(LedgerApi(), 1)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), 'Bus fare');
    await tester.enterText(fields.at(1), '10');
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Add expense'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bus fare'), findsOneWidget);
    await tester.tap(find.text('Settle up'));
    await tester.pumpAndSettle();
    expect(find.text('Pay with UPI app'), findsNothing);
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();
    expect(find.text('Mia paid you'), findsOneWidget);
    expect(find.text('Settle up'), findsNothing);
  });
}
