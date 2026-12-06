import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trackit_mobile2/api.dart';

/// Run against a disposable local TrackIt database with the mobile routes.
void main() {
  const port = int.fromEnvironment('TRACKIT_TEST_PORT');
  test(
    'two accounts invite, split, settle, and leave a group',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final url = Uri.parse('http://127.0.0.1:$port');
      final owner = TrackApi(url), guest = TrackApi(url);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final password = 'Fixture-$suffix!';
      Future<void> signup(TrackApi api, String prefix) async {
        final name = '$prefix$suffix', email = '$name@example.invalid';
        await api.request(
          '/api/auth/signup',
          method: 'POST',
          body: {
            'name': prefix,
            'username': name,
            'email': email,
            'password': password,
          },
        );
        await expectLater(
          api.login('credentials', {'email': email, 'password': 'incorrect'}),
          throwsA(
            isA<ApiError>().having(
              (e) => e.message,
              'message',
              'Incorrect email, username, or password.',
            ),
          ),
        );
        await api.login('credentials', {'email': email, 'password': password});
      }

      Future<Json> home(TrackApi api) async =>
          await api.request('/api/mobile/home');
      await signup(owner, 'owner');
      final me = (await home(owner))['user']['id'];
      final restored = TrackApi(url);
      expect(await restored.restore(), true);
      expect((await home(restored))['user']['id'], me);
      await signup(guest, 'guest');
      final them = (await home(guest))['user']['id'];
      final linkedGroup = (await owner.request(
        '/api/groups',
        method: 'POST',
        body: {'name': 'Link-only trip'},
      ))['groupId'];
      final linkPath =
          (await owner.request('/api/mobile/groups/$linkedGroup'))['invitePath']
              as String;
      final joinPath = '/api/mobile$linkPath';
      expect((await guest.request(joinPath))['name'], 'Link-only trip');
      for (var attempt = 0; attempt < 2; attempt++) {
        expect(
          (await guest.request(joinPath, method: 'POST'))['groupId'],
          linkedGroup,
        );
      }
      final members =
          (await guest.request('/api/mobile/groups/$linkedGroup'))['members']
              as List;
      expect(members.where((member) => member['id'] == them), hasLength(1));
      await owner.request('/api/groups/$linkedGroup', method: 'DELETE');
      final groupId = (await owner.request(
        '/api/groups',
        method: 'POST',
        body: {'name': 'Test trip'},
      ))['groupId'];
      final group = '/api/groups/$groupId',
          detail = '/api/mobile/groups/$groupId';
      final invite = (await owner.request(
        detail,
      ))['invitePath'].split('/').last;
      await owner.request(
        '$group/members',
        method: 'POST',
        body: {'userId': them},
      );
      final inv = (await home(guest))['invitations'].first;
      await guest.request(
        "/api/invitations/${inv['id']}",
        method: 'PATCH',
        body: {'status': 'accepted'},
      );
      expect(
        (await guest.request(
          '/api/mobile/groups?q=trip',
        ))['groups'].first['id'],
        groupId,
      );
      expect(
        (await guest.request('/api/mobile/join/$invite'))['name'],
        'Test trip',
      );
      await guest.request('/api/mobile/join/$invite', method: 'POST');
      final expense = {
        'description': 'Dinner',
        'amount': '100.00',
        'paidByUserId': me,
        'splitType': 'equal',
        'excludedUserIds': [],
        'customSplits': [],
      };
      await owner.request('$group/expenses', method: 'POST', body: expense);
      var data = await guest.request(detail);
      expect(data['debts'].single['amount'], 50);
      final log = data['logs'].single;
      expect(log['split']['splitType'], 'equal');
      final path = "$group/expenses/${log['id']}";
      await owner.request(
        path,
        method: 'PUT',
        body: {
          ...expense,
          'splitType': 'equal-except',
          'excludedUserIds': [them],
        },
      );
      expect((await owner.request(detail))['debts'], isEmpty);
      await owner.request(
        path,
        method: 'PUT',
        body: {
          ...expense,
          'splitType': 'custom',
          'customSplits': [
            {'userId': me, 'amount': '30'},
            {'userId': them, 'amount': '70'},
          ],
        },
      );
      data = await guest.request(detail);
      expect(data['logs'].single['split']['splitType'], 'custom');
      expect(data['simplifiedDebts'].single['amount'], 70);
      final payment = await guest.request(
        '/api/settlements',
        method: 'POST',
        body: {'groupId': groupId, 'receiverId': me, 'amount': '70.00'},
      );
      expect((await owner.request(detail))['debts'], isEmpty);
      final paymentPath = "$group/settlements/${payment['settlementId']}";
      await owner.request(
        paymentPath,
        method: 'PATCH',
        body: {'amount': '45.50'},
      );
      data = await guest.request(detail);
      expect(data['debts'].single['amount'], 24.5);
      expect(data['simplifiedDebts'].single['amount'], 24.5);
      await guest.request(
        paymentPath,
        method: 'PATCH',
        body: {'amount': '70.00'},
      );
      expect((await owner.request(detail))['debts'], isEmpty);
      await owner.request(
        group,
        method: 'PATCH',
        body: {'allowMemberRename': false},
      );
      await owner.request(group, method: 'PATCH', body: {'name': 'Weekend'});
      final renamed = await owner.request(
        '/api/account/profile',
        method: 'PATCH',
        body: {'name': 'Trip owner'},
      );
      expect(renamed['name'], 'Trip owner');
      await guest.request(
        '/api/account/password',
        method: 'POST',
        body: {'currentPassword': password, 'newPassword': 'New$password'},
      );
      await guest.signOut();
      await guest.login('credentials', {
        'email': 'guest$suffix',
        'password': 'New$password',
      });
      await guest.request('$group/members/$them', method: 'DELETE');
      expect((await home(guest))['groups'], isEmpty);
      await owner.request(path, method: 'DELETE');
      await owner.request(group, method: 'DELETE');
      await guest.request('/api/account', method: 'DELETE');
      await owner.request('/api/account', method: 'DELETE');
    },
    skip: port == 0 ? 'Requires an isolated local TrackIt server' : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
