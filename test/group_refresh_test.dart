import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trackit_mobile2/api.dart';
import 'package:trackit_mobile2/group.dart';
import 'package:trackit_mobile2/home.dart';
import 'package:trackit_mobile2/upi.dart';

class LedgerApi extends TrackApi {
  LedgerApi({this.viewer = 1}) : super(Uri.parse('https://example.org'));
  final int viewer;
  final logs = <Json>[];
  final from = {'userId': 2, 'name': 'Mia'};
  final to = {'userId': 1, 'name': 'Sam'};
  bool settled = false;
  String? createdGroup;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Json? body,
    bool form = false,
  }) async {
    if (path == '/api/mobile/home') {
      return {
        'user': {'name': 'Sam'},
        'groups': [],
        'invitations': [],
      };
    }
    if (path.startsWith('/api/mobile/groups?')) return {'groups': []};
    if (path == '/api/groups' && method == 'POST') {
      createdGroup = body!['name'];
      return {'groupId': 1};
    }
    if (method == 'PATCH' && path == '/api/groups/1/settlements/2') {
      logs.singleWhere((log) => log['id'] == 2)['amount'] = body!['amount'];
      return {'success': true};
    }
    if (method == 'DELETE' && path == '/api/groups/1/settlements/2') {
      logs.removeWhere((log) => log['kind'] == 'settlement' && log['id'] == 2);
      settled = false;
      return {'success': true};
    }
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
        'name': createdGroup ?? 'Trip',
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
    'pulling down a short group page fetches other members’ changes',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = LedgerApi();
      await tester.pumpWidget(MaterialApp(home: GroupPage(api, 1)));
      await tester.pumpAndSettle();
      expect(find.text('Mia owes you'), findsOneWidget);
      expect(find.text('Mia paid you'), findsNothing);

      await api.request(
        '/api/settlements',
        method: 'POST',
        body: {'amount': '5'},
      );
      final list = find.byType(ListView);
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .maxScrollExtent,
        0,
      );
      await tester.drag(list, const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text('Mia owes you'), findsNothing);
      expect(find.text('Mia paid you'), findsOneWidget);
    },
  );

  for (final dashboard in [true, false]) {
    testWidgets(
      'create a group from the ${dashboard ? "dashboard" : "all groups page"}',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        final api = LedgerApi();
        await tester.pumpWidget(
          MaterialApp(
            home: dashboard
                ? HomePage(api: api, logout: () {}, onJoinHandled: () {})
                : AllGroups(api),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Group name'), findsNothing);
        await tester.tap(find.byTooltip('Create group'));
        await tester.pumpAndSettle();
        final submit = find.widgetWithText(FilledButton, 'Create group');
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
        await tester.enterText(
          find.widgetWithText(TextField, 'Group name'),
          '  Flatmates  ',
        );
        await tester.pump();
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(api.createdGroup, 'Flatmates');
        expect(find.byType(GroupPage), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
      },
    );
  }

  test('QR payload encodes the recipient and INR amount', () {
    final uri = Uri.parse(upiQrPayload('sam@bank', 'Sam & Co', '2.50'));
    expect(uri.scheme, 'upi');
    expect(uri.host, 'pay');
    expect(uri.queryParameters, {
      'pa': 'sam@bank',
      'pn': 'Sam & Co',
      'am': '2.50',
      'cu': 'INR',
    });
  });

  testWidgets(
    'UPI uses the creditor and edited amount until explicitly recorded',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = LedgerApi(viewer: 2);
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = SystemChannels.platform;
      String? copied;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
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
      await tester.tap(find.byTooltip('Copy UPI ID'));
      await tester.pump();
      expect(copied, 'sam@bank');
      await tester.enterText(amount, '2.5');
      await tester.tap(find.text('Generate QR code'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('UPI payment QR code for sam@bank'),
        findsOneWidget,
      );
      expect(find.text('₹2.50'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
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
    expect(find.text('sam@bank'), findsOneWidget);
    await tester.tap(find.text('Generate QR code'));
    await tester.pumpAndSettle();
    expect(find.text('Pay Sam'), findsOneWidget);
    expect(
      find.bySemanticsLabel('UPI payment QR code for sam@bank'),
      findsOneWidget,
    );
    expect(find.widgetWithText(AlertDialog, '₹5.00'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();
    expect(find.text('Mia paid you'), findsOneWidget);
    expect(find.text('Settle up'), findsNothing);
    final row = find.text('Mia paid you');
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('5.00'), findsOneWidget);
    await tester.enterText(fields.at(0), '0');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a positive amount'), findsOneWidget);
    await tester.enterText(fields.at(0), '3.25');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('₹3.25'), findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('3.25'), findsOneWidget);
    final deleteAction = find.widgetWithText(
      OutlinedButton,
      'Delete settlement',
    );
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Edit settlement'), findsOneWidget);
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete settlement'));
    await tester.pumpAndSettle();
    expect(find.text('Mia paid you'), findsNothing);
    expect(find.text('Bus fare'), findsOneWidget);
    expect(find.text('Mia owes you'), findsOneWidget);
  });
}
