import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'auth.dart';
import 'group.dart';
import 'ui.dart';

class HomePage extends StatefulWidget {
  final TrackApi api;
  final VoidCallback logout, onJoinHandled;
  final String? initialJoin;
  const HomePage({
    super.key,
    required this.api,
    required this.logout,
    required this.onJoinHandled,
    this.initialJoin,
  });
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<Json> data = load();
  Future<Json> load() async =>
      await widget.api.request('/api/mobile/home') as Json;
  void refresh() {
    if (!mounted) return;
    setState(() {
      data = load();
    });
  }

  @override
  void initState() {
    super.initState();
    final token = widget.initialJoin;
    if (token != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onJoinHandled();
        join(token);
      });
    }
  }

  Future<void> group(int id) async {
    await push(context, GroupPage(widget.api, id));
    refresh();
  }

  Future<void> join(String token) async {
    try {
      final path = '/api/mobile/join/${Uri.encodeComponent(token)}';
      final preview = await widget.api.request(path);
      if (!mounted) return;
      int? id;
      final ok = await formDialog(context, 'Join ${preview['name']}?', [], (
        _,
      ) async {
        id = (await widget.api.request(path, method: 'POST'))['groupId'];
      }, button: 'Join group');
      if (ok && mounted) await group(id!);
    } catch (e) {
      if (mounted) message(context, e.toString());
    }
  }

  Future<void> importLink() async {
    final uri = await copiedLink(context, widget.api);
    if (uri == null || !mounted) return;
    if (uri.path == '/reset-password') {
      await recovery(context, widget.api, uri.fragment);
    } else {
      await join(uri.pathSegments.last);
    }
  }

  Widget groupCard(Json g) {
    final net = (g['net'] as num).toDouble();
    final tone = net < 0
        ? negative
        : net > 0
        ? positive
        : muted;
    return InkWell(
      onTap: () => group(g['id']),
      child: panel([
        Row(
          children: [
            art('group-icon', 56),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title(g['name'], 18),
                  note(
                    "${g['memberCount']} ${g['memberCount'] == 1 ? 'member' : 'members'}",
                  ),
                ],
              ),
            ),
          ],
        ),
        const Divider(),
        Row(
          children: [
            Expanded(
              child: stacked([
                note('Total spent'),
                title(money(g['totalSpent']), 20),
              ], gap: 4),
            ),
            Expanded(
              child: stacked([
                Text(
                  net < 0
                      ? 'You owe'
                      : net > 0
                      ? "You're owed"
                      : 'Settled up',
                  style: TextStyle(color: tone),
                ),
                Text(
                  money(net.abs()),
                  style: TextStyle(color: tone, fontSize: 20),
                ),
              ], gap: 4),
            ),
          ],
        ),
      ]),
    );
  }

  Future<void> open(Widget page) async {
    await push(context, page);
    refresh();
  }

  @override
  Widget build(BuildContext c) => DataView(data, refresh, (d) {
    final user = d['user'] as Json,
        groups = rows(d['groups']),
        invitations = rows(d['invitations']);
    final h = DateTime.now().hour;
    final greeting = h < 5 || h >= 17
        ? 'Good evening'
        : h < 12
        ? 'Good morning'
        : 'Good afternoon';
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            art('logo-rupee', 28),
            const SizedBox(width: 8),
            title('TrackIt'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Invitations',
            icon: Badge(
              isLabelVisible: invitations.isNotEmpty,
              label: Text('${invitations.length}'),
              child: const Icon(Icons.notifications_outlined),
            ),
            onPressed: () => open(Invitations(widget.api, invitations)),
          ),
          IconButton(
            tooltip: 'Profile',
            onPressed: () => open(Profile(widget.api, user, widget.logout)),
            icon: avatar(user),
          ),
          IconButton(
            tooltip: 'Open copied link',
            onPressed: importLink,
            icon: const Icon(Icons.link),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          refresh();
          await data;
        },
        child: PageBody([
          stacked([
            note('$greeting,'),
            title(user['name'] ?? 'there', 36),
            note('Keep track of shared expenses, all in one place.'),
          ], gap: 4),
          panel([
            title('Create a new group'),
            note(
              'Start tracking expenses with your friends, roommates or teammates.',
            ),
            CreateGroupForm(widget.api, group, hero: true),
          ]),
          Row(
            children: [
              Expanded(
                child: title(
                  "Your groups (${d['groupCount'] ?? groups.length})",
                  20,
                ),
              ),
              TextButton(
                onPressed: () => open(AllGroups(widget.api)),
                child: const Text('All groups →'),
              ),
            ],
          ),
          if (groups.isEmpty)
            panel([
              note(
                'No groups yet. Create your first one above to get started.',
              ),
            ]),
          for (final g in groups.take(3)) groupCard(g),
        ]),
      ),
    );
  });
}

class CreateGroupForm extends StatefulWidget {
  final TrackApi api;
  final Future<void> Function(int) open;
  final bool hero;
  const CreateGroupForm(this.api, this.open, {super.key, this.hero = false});
  @override
  State<CreateGroupForm> createState() => _CreateGroupFormState();
}

class _CreateGroupFormState extends State<CreateGroupForm> {
  final name = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> create() async {
    if (busy || name.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final group = await widget.api.request(
        '/api/groups',
        method: 'POST',
        body: {'name': name.text.trim()},
      );
      if (!mounted) return;
      name.clear();
      await widget.open(group['groupId']);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final input = TextField(
      controller: name,
      enabled: !busy,
      maxLength: 255,
      decoration: const InputDecoration(
        counterText: '',
        hintText: 'Group name',
        prefixIcon: Icon(Icons.people_outline),
      ),
      onSubmitted: (_) => create(),
      onChanged: (_) => setState(() {}),
    );
    final button = FilledButton(
      onPressed: busy || name.text.trim().isEmpty ? null : create,
      child: Text(
        busy
            ? 'Creating…'
            : widget.hero
            ? 'Create group →'
            : 'Create',
      ),
    );
    return stacked([
      if (MediaQuery.sizeOf(c).width < 640) ...[
        input,
        button,
      ] else
        Row(
          children: [
            Expanded(child: input),
            const SizedBox(width: 12),
            button,
          ],
        ),
      if (error != null) Text(error!, style: const TextStyle(color: negative)),
    ]);
  }
}

class AllGroups extends StatefulWidget {
  final TrackApi api;
  const AllGroups(this.api, {super.key});
  @override
  State<AllGroups> createState() => _AllGroupsState();
}

class _AllGroupsState extends State<AllGroups> {
  late Future<Json> data = load();
  Future<Json> load() async => await widget.api.request(
    Uri(
      path: '/api/mobile/groups',
      queryParameters: {'page': '${page + 1}', 'q': query},
    ).toString(),
  );
  Timer? delay;
  @override
  void dispose() {
    delay?.cancel();
    super.dispose();
  }

  void refresh() {
    if (!mounted) return;
    setState(() {
      data = load();
    });
  }

  int page = 0;
  String query = '';
  Future<void> open(int id) async {
    await push(context, GroupPage(widget.api, id));
    refresh();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: bar('All groups'),
    body: DataView(data, refresh, (d) {
      final list = rows(d['groups']);
      final p = page;
      return PageBody([
        title('Create Group'),
        panel([CreateGroupForm(widget.api, open)]),
        Row(
          children: [
            title('Your groups'),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'Search groups',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (s) {
                  delay?.cancel();
                  delay = Timer(const Duration(milliseconds: 300), () {
                    query = s;
                    page = 0;
                    refresh();
                  });
                },
              ),
            ),
          ],
        ),
        if (list.isEmpty)
          note(
            query.isEmpty ? 'No groups yet.' : 'No groups match your search.',
          ),
        for (final g in list)
          panel([
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: art('group-icon', 42),
              title: Text(g['name']),
              subtitle: Text("${g['memberCount']} members"),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(g['id']),
            ),
          ], padding: 12),
        if (p > 0 || d["hasNext"] == true)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: p > 0
                    ? () {
                        page = p - 1;
                        refresh();
                      }
                    : null,
                child: const Text('Previous'),
              ),
              Text('Page ${p + 1}'),
              TextButton(
                onPressed: d["hasNext"] == true
                    ? () {
                        page = p + 1;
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

class Invitations extends StatefulWidget {
  final TrackApi api;
  final List<Json> invitations;
  const Invitations(this.api, this.invitations, {super.key});
  @override
  State<Invitations> createState() => _InvitationsState();
}

class _InvitationsState extends State<Invitations> {
  late final pending = [...widget.invitations];
  bool busy = false;
  Future<void> respond(Json i, String status) async {
    setState(() => busy = true);
    try {
      await widget.api.request(
        "/api/invitations/${i['id']}",
        method: 'PATCH',
        body: {'status': status},
      );
      if (mounted) setState(() => pending.remove(i));
    } catch (e) {
      if (mounted) message(context, e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: bar('Group invitations'),
    body: PageBody([
      if (pending.isEmpty) note("You're all caught up"),
      for (final i in pending)
        panel([
          Text("@${i['inviter']} invited you to join ${i['groupName']}."),
          Row(
            children: [
              FilledButton(
                onPressed: busy ? null : () => respond(i, 'accepted'),
                child: const Text('Accept'),
              ),
              TextButton(
                onPressed: busy ? null : () => respond(i, 'declined'),
                child: const Text('Decline'),
              ),
            ],
          ),
        ]),
    ]),
  );
}

class Profile extends StatefulWidget {
  final TrackApi api;
  final Json user;
  final VoidCallback logout;
  const Profile(this.api, this.user, this.logout, {super.key});
  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  late final user = {...widget.user};
  Future<void> edit(String key, String label) async {
    final ok = await formDialog(
      context,
      key == 'upi_id' && user[key] == null ? 'Add UPI ID' : 'Edit $label',
      [InputSpec(key, label, value: user[key] ?? '')],
      (v) async {
        final response = await widget.api.request(
          key == 'upi_id' ? '/api/mobile/profile/upi' : '/api/account/profile',
          method: 'PATCH',
          body: v,
        );
        user[key] = response[key];
      },
    );
    if (ok && mounted) setState(() {});
  }

  Future<void> password() async {
    final has = user['hasPassword'] == 1;
    final ok = await formDialog(
      context,
      has ? 'Change password' : 'Set password',
      [
        if (has)
          const InputSpec('currentPassword', 'Current password', secret: true),
        const InputSpec('newPassword', 'New password', secret: true),
        const InputSpec('confirm', 'Confirm new password', secret: true),
      ],
      (v) async {
        if (v['confirm'] != v['newPassword']) {
          throw const ApiError("Your passwords don’t match.");
        }
        await widget.api.request(
          '/api/account/password',
          method: 'POST',
          body: {
            if (has) 'currentPassword': v['currentPassword'],
            'newPassword': v['newPassword'],
          },
        );
      },
    );
    if (ok && mounted) setState(() => user['hasPassword'] = 1);
  }

  Future<void> exit(bool delete) async {
    final ok = await formDialog(
      context,
      delete ? 'Delete account?' : 'Sign out?',
      [],
      (_) async {
        if (delete) {
          await widget.api.request('/api/account', method: 'DELETE');
          await widget.api.clear();
        } else {
          await widget.api.signOut();
        }
      },
      detail: delete
          ? "You'll be removed from all groups. You can only delete your account when settled up in every group. This cannot be undone."
          : null,
      button: delete ? 'Delete account' : 'Sign out',
      danger: delete,
    );
    if (ok) widget.logout();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: bar('Profile'),
    body: PageBody([
      panel([
        Align(
          alignment: Alignment.centerLeft,
          child: CircleAvatar(
            radius: 48,
            backgroundColor: strong.withValues(alpha: .20),
            child: Transform.scale(scale: 2, child: avatar(user)),
          ),
        ),
        const Text(
          'YOUR PROFILE',
          style: TextStyle(
            color: accent,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.6,
          ),
        ),
        Row(
          children: [
            Expanded(child: title("@${user['username']}", 30)),
            IconButton(
              tooltip: 'Edit username',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => edit('username', 'username'),
            ),
          ],
        ),
        note(user['email']),
        const Divider(),
        for (final field in [
          ('Name', user['name'], Icons.person_outline),
          ('Email', user['email'], Icons.mail_outline),
          (
            'Member since',
            date(user['created_at'], long: true),
            Icons.calendar_today_outlined,
          ),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(field.$3, color: accent),
            title: Text(
              field.$1.toUpperCase(),
              style: const TextStyle(
                fontSize: 11,
                letterSpacing: 1.3,
                color: muted,
              ),
            ),
            subtitle: Text(
              field.$2 ?? '',
              style: const TextStyle(fontSize: 16, color: ink),
            ),
            trailing: field.$1 == 'Name'
                ? IconButton(
                    tooltip: 'Edit name',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => edit('name', 'name'),
                  )
                : null,
          ),
      ]),
      panel([
        title('UPI ID'),
        note(user['upi_id'] ?? 'Add your UPI ID so group members can pay you.'),
        OutlinedButton(
          onPressed: () => edit('upi_id', 'UPI ID'),
          child: Text(user['upi_id'] == null ? 'Add UPI ID' : 'Edit UPI ID'),
        ),
      ]),
      panel([
        title('Password'),
        OutlinedButton(
          onPressed: password,
          child: Text(
            user['hasPassword'] == 1 ? 'Change password' : 'Set password',
          ),
        ),
      ]),
      OutlinedButton(
        onPressed: () => exit(false),
        child: const Text('Sign out'),
      ),
      TextButton(
        onPressed: () => exit(true),
        child: const Text('Delete account', style: TextStyle(color: negative)),
      ),
    ]),
  );
}
