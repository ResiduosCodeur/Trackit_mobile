import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'ui.dart';

class SettingsPage extends StatefulWidget {
  final TrackApi api;
  final int id;
  final Json initial;
  const SettingsPage(this.api, this.id, this.initial, {super.key});
  @override
  State<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsPage> {
  late Future<Json> data = Future.value(widget.initial);
  String get endpoint => '/api/groups/${widget.id}';
  bool saving = false;
  Future<void> refresh() async {
    if (mounted) {
      setState(() {
        data = widget.api
            .request('/api/mobile/groups/${widget.id}')
            .then((d) => d as Json);
      });
      await data.then<void>((_) {}, onError: (Object _) {});
    }
  }

  Future<void> toggle(String key, bool value) async {
    setState(() => saving = true);
    try {
      await widget.api.request(endpoint, method: 'PATCH', body: {key: value});
      refresh();
    } catch (e) {
      if (mounted) message(context, e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> remove(
    String label,
    String detail,
    String path, {
    bool leave = false,
  }) async {
    final ok = await formDialog(
      context,
      '$label?',
      [],
      (_) async {
        await widget.api.request(path, method: 'DELETE');
      },
      button: label,
      danger: true,
      detail: detail,
    );
    if (!ok || !mounted) return;
    if (leave) {
      Navigator.pop(context, true);
    } else {
      refresh();
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: bar('Group settings'),
    body: DataView(data, refresh, (d) {
      final a = d['access'], g = d['group'], members = rows(d['members']);
      final leader = a['isCreator'] == true,
          canAdd = leader || a['allowMemberAdd'] == true;
      final otherIds = members.where((m) => m['id'] != a['creatorId']).toList()
        ..sort((a, b) => (a['id'] as int).compareTo(b['id']));
      return PageBody([
        Row(
          children: [
            art('group-icon', 72),
            const SizedBox(width: 12),
            Expanded(
              child: stacked([
                title('Group settings', 30),
                note(g['name']),
              ], gap: 4),
            ),
          ],
        ),
        panel([
          note('Group name'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(g['name']),
            trailing: leader || a['allowMemberRename'] == true
                ? IconButton(
                    tooltip: 'Rename group',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () async {
                      final ok = await formDialog(
                        c,
                        'Rename group',
                        [InputSpec('name', 'Group name', value: g['name'])],
                        (v) async {
                          await widget.api.request(
                            endpoint,
                            method: 'PATCH',
                            body: v,
                          );
                        },
                      );
                      if (ok) refresh();
                    },
                  )
                : null,
          ),
          if (canAdd) ...[
            const Divider(),
            title('Group invite link', 18),
            note('Anyone with this link can sign in and join the group.'),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: widget.api.linkSite
                        .resolve(d['invitePath'])
                        .toString(),
                  ),
                );
                if (c.mounted) message(c, 'Invite link copied.');
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy invite link'),
            ),
          ],
        ]),
        if (leader)
          panel([
            title('Member permissions'),
            for (final opt in [
              ('allowMemberRename', 'Allow members to change the group name'),
              ('allowMemberAdd', 'Allow members to invite people'),
            ])
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(opt.$2),
                value: a[opt.$1] == true,
                onChanged: saving ? null : (v) => toggle(opt.$1, v),
              ),
          ]),
        panel([
          title('Members'),
          if (canAdd)
            OutlinedButton.icon(
              onPressed: () => push(c, InvitePage(widget.api, widget.id)),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Invite member'),
            ),
          for (final m in members)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: avatar(m),
              title: Text(
                "${m['name']}${m['id'] == a['userId'] ? ' (You)' : ''}",
              ),
              subtitle: Text(
                "${m['id'] == a['creatorId'] ? 'Owner · ' : ''}${m['email']}",
              ),
              trailing: leader && m['id'] != a['creatorId']
                  ? IconButton(
                      tooltip: 'Remove member',
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () => remove(
                        'Remove member',
                        "Remove ${m['name']} from ${g['name']}?",
                        "$endpoint/members/${m['id']}",
                      ),
                    )
                  : null,
            ),
        ]),
        OutlinedButton(
          onPressed: () => remove(
            'Leave group',
            leader
                ? (otherIds.isEmpty
                      ? 'Leaving will delete this group and its expenses.'
                      : "${otherIds.first['name']} will become the new leader.")
                : "You will leave ${g['name']}.",
            "$endpoint/members/${a['userId']}",
            leave: true,
          ),
          child: const Text('Leave group'),
        ),
        if (leader)
          TextButton(
            onPressed: () => remove(
              'Delete group',
              'This permanently deletes the group and its expenses.',
              endpoint,
              leave: true,
            ),
            child: const Text(
              'Delete group',
              style: TextStyle(color: negative),
            ),
          ),
      ], onRefresh: refresh);
    }),
  );
}

class InvitePage extends StatefulWidget {
  final TrackApi api;
  final int id;
  const InvitePage(this.api, this.id, {super.key});
  @override
  State<InvitePage> createState() => _InviteState();
}

class _InviteState extends State<InvitePage> {
  String query = '';
  List<Json> matches = [];
  Json? selected;
  String? error;
  bool busy = false;
  Timer? timer;
  int searchVersion = 0;
  String get path => '/api/groups/${widget.id}/members';
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void search(String value) {
    timer?.cancel();
    searchVersion++;
    setState(() {
      query = value.trim();
      selected = null;
      error = null;
      matches = [];
    });
    final term = query;
    if (term.isEmpty || term.contains('@', 1)) return;
    timer = Timer(const Duration(milliseconds: 300), refreshMatches);
  }

  Future<void> refreshMatches() async {
    timer?.cancel();
    final term = query;
    if (term.isEmpty || term.contains('@', 1)) return;
    final version = ++searchVersion;
    try {
      final data = await widget.api.request(
        Uri(path: path, queryParameters: {'q': term}).toString(),
      );
      if (mounted && version == searchVersion)
        setState(() {
          matches = rows(data);
          selected = matches
              .where((m) => m['id'] == selected?['id'])
              .firstOrNull;
          error = null;
        });
    } catch (e) {
      if (mounted && version == searchVersion)
        setState(() => error = e.toString());
    }
  }

  Future<void> invite() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
        path,
        method: 'POST',
        body: selected == null ? {'email': query} : {'userId': selected!['id']},
      );
      if (mounted) {
        message(context, 'Invitation sent.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: bar('Invite member'),
    body: PageBody([
      TextField(
        decoration: const InputDecoration(
          labelText: 'Username or email address',
        ),
        onChanged: search,
      ),
      for (final m in matches)
        ListTile(
          title: Text("@${m['username']}"),
          selected: m == selected,
          trailing: m == selected ? const Icon(Icons.check) : null,
          onTap: () => setState(() => selected = m),
        ),
      if (error != null) Text(error!, style: const TextStyle(color: negative)),
      FilledButton(
        onPressed: busy || query.isEmpty ? null : invite,
        child: const Text('Send invitation'),
      ),
    ], onRefresh: refreshMatches),
  );
}
