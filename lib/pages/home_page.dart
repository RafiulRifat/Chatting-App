import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/thread.dart';
import '../services/auth/auth_service.dart';
import '../services/chat/chat_service.dart';
import '../themes/theme_provider.dart';
import 'chat_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final chat = ChatService();
  late final people = chat.profiles.snapshots();
  late final threads = chat.inbox;
  late final blocks = chat.blocked.snapshots();
  String query = '';
  bool unreadOnly = false;
  Future<void> rename(String name) async {
    final c = TextEditingController(text: name);
    final next = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Display name'),
                content: TextField(
                    controller: c,
                    maxLength: 40,
                    autofocus: true,
                    decoration: const InputDecoration(
                        helperText: 'Visible to signed-in people')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () {
                        if (c.text.trim().isNotEmpty) {
                          Navigator.pop(ctx, c.text.trim());
                        }
                      },
                      child: const Text('Save'))
                ]));
    if (next != null) {
      try {
        await AuthService().profile(next);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not save profile.')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Kotha Barta'), actions: [
        IconButton(
            tooltip: 'Toggle theme',
            icon: const Icon(Icons.contrast),
            onPressed: context.read<ThemeProvider>().toggleTheme),
        IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: AuthService().signOut)
      ]),
      body: SafeArea(
          child: StreamBuilder(
              stream: people,
              builder: (context, p) => StreamBuilder(
                  stream: threads,
                  builder: (context, t) => StreamBuilder(
                      stream: blocks,
                      builder: (context, b) {
                        if (p.hasError || t.hasError || b.hasError) {
                          return const Center(
                              child: Text(
                                  'Cannot load chats. Check connection and Firebase permissions.'));
                        }
                        if (!p.hasData || !t.hasData || !b.hasData) {
                          return const Center(
                              child: CircularProgressIndicator());
                        }
                        final names = {
                          for (final d in p.data!.docs)
                            d.id: d.data()['name'] as String
                        };
                        final mine = names[chat.me];
                        if (mine == null) {
                          return Center(
                              child: FilledButton.icon(
                                  onPressed: () => rename(''),
                                  icon: const Icon(Icons.person_add_alt),
                                  label:
                                      const Text('Choose your display name')));
                        }
                        names.remove(chat.me);
                        final blocked = b.data!.docs.map((d) => d.id).toSet();
                        final rooms = <String, Data>{};
                        for (final doc in t.data!.docs) {
                          final data = doc.data();
                          for (final uid in data['members'] as List) {
                            if (uid != chat.me) rooms[uid] = data;
                          }
                        }
                        bool unread(String uid) {
                          final d = rooms[uid];
                          return !blocked.contains(uid) &&
                              hasUnread(d?['sender'], chat.me, d?['last'],
                                  d?['seen']?[chat.me]);
                        }

                        int time(String uid) =>
                            rooms[uid]?['updated']?.millisecondsSinceEpoch ?? 0;
                        final ids = names.keys
                            .where((uid) =>
                                names[uid]!.toLowerCase().contains(query) &&
                                (!unreadOnly || unread(uid)))
                            .toList()
                          ..sort((a, b) => time(b) == time(a)
                              ? names[a]!.compareTo(names[b]!)
                              : time(b).compareTo(time(a)));
                        return Center(
                            child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 720),
                                child: Column(children: [
                                  ListTile(
                                      leading: const Icon(
                                          Icons.account_circle_outlined),
                                      title: Text(mine),
                                      trailing: const Icon(Icons.edit_outlined),
                                      onTap: () => rename(mine)),
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16),
                                      child: TextField(
                                          decoration: InputDecoration(
                                              hintText: 'Search people',
                                              prefixIcon:
                                                  const Icon(Icons.search),
                                              border:
                                                  const OutlineInputBorder(),
                                              suffixIcon: IconButton(
                                                  tooltip: 'Unread only',
                                                  isSelected: unreadOnly,
                                                  icon: const Icon(Icons
                                                      .mark_chat_unread_outlined),
                                                  selectedIcon: const Icon(
                                                      Icons.mark_chat_unread),
                                                  onPressed: () => setState(
                                                      () => unreadOnly =
                                                          !unreadOnly))),
                                          onChanged: (v) => setState(() =>
                                              query = v.trim().toLowerCase()))),
                                  Expanded(
                                      child: ids.isEmpty
                                          ? Center(
                                              child: Text(unreadOnly
                                                  ? 'No unread chats'
                                                  : 'No matching people yet'))
                                          : ListView.builder(
                                              itemCount: ids.length,
                                              itemBuilder: (context, i) {
                                                final uid = ids[i],
                                                    name = names[uid]!;
                                                final off =
                                                    blocked.contains(uid);
                                                return ListTile(
                                                    leading: CircleAvatar(
                                                        child: Text(name
                                                            .characters.first
                                                            .toUpperCase())),
                                                    title: Text(name),
                                                    subtitle: Text(off
                                                        ? 'Blocked'
                                                        : unread(uid)
                                                            ? 'New message'
                                                            : rooms.containsKey(
                                                                    uid)
                                                                ? 'Open conversation'
                                                                : 'Start a chat'),
                                                    trailing:
                                                        PopupMenuButton<String>(
                                                            onSelected:
                                                                (_) async {
                                                              try {
                                                                await chat
                                                                    .setBlocked(
                                                                        uid,
                                                                        !off);
                                                              } catch (_) {
                                                                if (context
                                                                    .mounted) {
                                                                  ScaffoldMessenger.of(
                                                                          context)
                                                                      .showSnackBar(const SnackBar(
                                                                          content:
                                                                              Text('Could not update block.')));
                                                                }
                                                              }
                                                            },
                                                            itemBuilder: (_) =>
                                                                [
                                                                  PopupMenuItem(
                                                                      value:
                                                                          'toggle',
                                                                      child: Text(off
                                                                          ? 'Unblock'
                                                                          : 'Block'))
                                                                ]),
                                                    onTap: off
                                                        ? null
                                                        : () => Navigator.push(
                                                            context,
                                                            MaterialPageRoute(
                                                                builder: (_) =>
                                                                    ChatPage(
                                                                        name:
                                                                            name,
                                                                        peer:
                                                                            uid))));
                                              }))
                                ])));
                      })))));
}
