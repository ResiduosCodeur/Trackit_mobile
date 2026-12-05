import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trackit_mobile2/api.dart';
import 'package:trackit_mobile2/auth.dart';
import 'package:trackit_mobile2/expense.dart';

class RecordingApi extends TrackApi {
  RecordingApi() : super(Uri.parse('https://example.org'));
  final calls = <Json>[];
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Json? body,
    bool form = false,
  }) async {
    calls.add({'path': path, 'method': method, 'body': body});
    return {'success': true};
  }
}

void main() {
  testWidgets('sign-in and sign-up controls render locally', (tester) async {
    final api = RecordingApi();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(api: api, authenticated: () {}, onInvite: (_) {}),
      ),
    );
    expect(find.text('TrackIt'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -380));
    await tester.pumpAndSettle();
    expect(find.text('Email or username'), findsOneWidget);
    await tester.tap(find.text('Create account').first);
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(4));
    for (final label in ['Name', 'Username', 'Email', 'Password']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOneWidget);
    expect(api.calls, isEmpty);
  });
  testWidgets('expense editor keeps entered data after invalid amount', (
    tester,
  ) async {
    final api = RecordingApi();
    await tester.pumpWidget(
      MaterialApp(
        home: ExpensePage(api, 12, 1, [
          {'id': 1, 'name': 'Alex', 'email': 'a@example.org'},
        ]),
      ),
    );
    await tester.enterText(find.byType(TextFormField).at(0), 'Train ticket');
    await tester.enterText(find.byType(TextFormField).at(1), '12.345');
    await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
    await tester.pumpAndSettle();
    expect(find.textContaining('up to two decimal places'), findsOneWidget);
    expect(find.text('Train ticket'), findsOneWidget);
    expect(api.calls, isEmpty);
    await tester.enterText(find.byType(TextFormField).at(1), '12.34');
    await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
    await tester.pumpAndSettle();
    expect(api.calls.single['body']['amount'], '12.34');
    expect(api.calls.single['body']['paidByUserId'], 1);
  });
}
