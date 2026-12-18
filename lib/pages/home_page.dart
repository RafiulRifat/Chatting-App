import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../models/thread.dart';
import '../services/chat/chat_service.dart';
import '../themes/theme_provider.dart';
import 'chat_page.dart';
import 'tools.dart';
import 'safety.dart';
import 'media.dart';
import 'calls.dart';
import 'operations.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final chat = ChatService();
  late final people = chat.profiles.snapshots();
  late final threads = chat.inbox;
  late final blocks = chat.blocked.snapshots();
  late final prefs = chat.prefs.snapshots();
  late final invites = chat.profile.collection('invites').snapshots();
  final filter = TextEditingController();
  Timer? pulse;
  int tab = 0, chip = 0;
  bool visible = true;
  bool sharing = false;
  bool ready = false;
  final heads = <String, String>{};
  bool initial = true;
  void observe(
      List<Doc> docs, Set<String> blocked, Data pref, Map<String, Data> users) {
    for (final doc in docs) {
      final d = doc.data();
      final id = d['last'] as String?;
      if (id == null || heads[doc.id] == id) continue;
      heads[doc.id] = id;
      final sender = d['sender'] as String;
      if (sender == chat.me ||
          blocked.contains(sender) ||
          d['seen']?[chat.me] == id) continue;
      if (!isGroup(doc.id) && d['delivered']?[chat.me] != id) {
        doc.reference
            .update({'delivered.${chat.me}': id}).catchError((Object _) {});
      }
      final peer = isGroup(doc.id) ? doc.id : sender;
      if (!initial &&
          visible &&
          pref['mute']?.contains(peer) != true &&
          pref['archive']?.contains(peer) != true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ModalRoute.of(context)?.isCurrent == true) {
            toast(context,
                "New message · ${d['title'] ?? users[sender]?['name'] ?? 'Chat'}");
          }
        });
      }
    }
    initial = false;
  }

  String query = '';
  final titles = ['Chats', 'People', 'Updates', 'Profile'];
  StreamSubscription<DocumentSnapshot<Data>>? calls;
  @override
  void initState() {
    super.initState();
    calls = listenCalls(context, chat);
    WidgetsBinding.instance.addObserver(this);
    pulse = Timer.periodic(const Duration(minutes: 2), (_) {
      if (mounted && visible) {
        setState(() {});
        beat();
      }
    });
  }

  void beat() {
    if (visible && sharing && ready) {
      chat.profile.update({'active': FieldValue.serverTimestamp()}).catchError(
          (Object _) {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = state == AppLifecycleState.resumed;
    if (visible) beat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    pulse?.cancel();
    calls?.cancel();
    filter.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      if (mounted) {
        toast(
            context,
            e is StateError
                ? e.message
                : 'Action unavailable. Check connection and permissions.');
      }
    }
  }

  Future<void> edit(Data profile) async {
    String name = profile['name'] ?? '',
        bio = profile['bio'] ?? '',
        handle = profile['handle'] ?? '';
    int icon = profile['avatar'] ?? 0;
    final form = GlobalKey<FormState>();
    final save = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                    title: const Text('Your profile'),
                    content: SingleChildScrollView(
                        child: Form(
                            key: form,
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Wrap(spacing: 6, children: [
                                    for (var i = 0; i < palettes.length; i++)
                                      ChoiceChip(
                                          selected: icon == i,
                                          showCheckmark: false,
                                          label: CircleAvatar(
                                              backgroundColor: palettes[i],
                                              radius: 10,
                                              child: icon == i
                                                  ? const Icon(Icons.check,
                                                      size: 14,
                                                      color: Colors.white)
                                                  : null),
                                          onSelected: (_) =>
                                              refresh(() => icon = i))
                                  ]),
                                  TextFormField(
                                      initialValue: name,
                                      autofocus: true,
                                      maxLength: 40,
                                      decoration: const InputDecoration(
                                          labelText: 'Display name'),
                                      validator: (v) => v!.trim().isEmpty
                                          ? 'Enter a name'
                                          : null,
                                      onChanged: (s) => name = s.trim()),
                                  TextFormField(
                                      initialValue: handle,
                                      maxLength: 24,
                                      decoration: const InputDecoration(
                                          labelText: 'Username (optional)',
                                          prefixText: '@'),
                                      validator: (_) => handle.isEmpty ||
                                              RegExp(r'^[a-z][a-z0-9_]{3,23}$')
                                                  .hasMatch(handle)
                                          ? null
                                          : '4–24 letters, digits or _, start with a letter',
                                      onChanged: (s) =>
                                          handle = s.trim().toLowerCase()),
                                  TextFormField(
                                      initialValue: bio,
                                      maxLength: 140,
                                      maxLines: 2,
                                      decoration: const InputDecoration(
                                          labelText: 'About'),
                                      onChanged: (s) => bio = s.trim()),
                                  const Text(
                                      'Signed-in users can see these details. Keep private information out of your bio.')
                                ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () {
                            if (form.currentState!.validate()) {
                              Navigator.pop(ctx, true);
                            }
                          },
                          child: const Text('Save'))
                    ])));
    if (save == true) {
      await run(() => chat.updateProfile(name, bio, handle, icon));
    }
  }

  void select(int t) {
    filter.clear();
    setState(() {
      tab = t;
      chip = 0;
      query = '';
    });
  }

  Future<void> group(bool join) async {
    final text = await prompt(
        context, join ? 'Enter group code' : 'Name your group', 48);
    if (text == null) return;
    await run(() async {
      String id;
      if (join) {
        if (!RegExp(r'^g-[a-zA-Z0-9]{20}$').hasMatch(text)) {
          throw StateError('Check your group code');
        }
        id = text;
        await chat.room(id).update({
          'members': FieldValue.arrayUnion([chat.me])
        });
      } else {
        id = await chat.createGroup(text);
      }
      if (!mounted) return;
      select(0);
      if (!join) {
        await Clipboard.setData(ClipboardData(text: id));
        if (mounted) {
          toast(
              context, 'Group code copied. Share privately to invite people.');
        }
      }
    });
  }

  Widget profilePane(Data mine, Data preferences, Set<String> blocked,
      Map<String, Data> people) {
    final user = FirebaseAuth.instance.currentUser!;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Center(child: avatar(mine, radius: 40)),
      Wrap(alignment: WrapAlignment.center, children: [
        TextButton(
            onPressed: () => run(() async {
                  final image = await profileImage();
                  if (image == null || !mounted) return;
                  if (await confirm(
                      context, 'Show this profile photo to signed-in users?')) {
                    await chat.profile.update({'photo': Blob(image)});
                  }
                }),
            child: const Text('Set photo')),
        if (mine.containsKey('photo'))
          TextButton(
              onPressed: () => run(
                  () => chat.profile.update({'photo': FieldValue.delete()})),
              child: const Text('Remove photo'))
      ]),
      ListTile(
          leading: const Icon(Icons.shield_outlined),
          title: const Text('Safety & privacy'),
          subtitle: const Text('Reports, data and account deletion requests'),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const SafetyCenter()))),
      const SizedBox(height: 12),
      Center(
          child: Text(mine['name'],
              style: Theme.of(context).textTheme.headlineSmall)),
      Center(child: Text(user.email ?? '')),
      ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: const Text('Edit profile'),
          subtitle: Text(mine['bio'] ?? ''),
          onTap: () => edit(mine)),
      SwitchListTile(
          title: const Text('Share recent activity'),
          subtitle: const Text(
              'Visible to signed-in people. Updated every two minutes.'),
          value: sharing,
          onChanged: (v) => run(() async {
                await chat.prefs.set({'presence': v}, SetOptions(merge: true));
                await chat.profile.update({
                  'active':
                      v ? FieldValue.serverTimestamp() : FieldValue.delete()
                });
              })),
      SwitchListTile(
          title: const Text('Dark mode'),
          value: context.watch<ThemeProvider>().isDarkMode,
          onChanged: (_) => context.read<ThemeProvider>().toggleTheme()),
      SwitchListTile(
          title: const Text('বাংলা · Bangla navigation'),
          value: context.watch<ThemeProvider>().bangla,
          onChanged: (v) => context.read<ThemeProvider>().language(v)),
      SwitchListTile(
          title: const Text('Data saver'),
          subtitle: const Text(
              'Load 15 messages at a time and reduce photo resolution.'),
          value: preferences['lite'] == true,
          onChanged: (v) =>
              run(() => chat.prefs.set({'lite': v}, SetOptions(merge: true)))),
      if (!user.emailVerified)
        ListTile(
            leading: const Icon(Icons.mark_email_unread_outlined),
            title: const Text('Verify email address'),
            onTap: () => run(() async {
                  await user.sendEmailVerification();
                  if (mounted) toast(context, 'Check your inbox.');
                })),
      ExpansionTile(
          title: Text('Blocked accounts (${blocked.length})'),
          children: [
            for (final uid in blocked)
              ListTile(
                  title: Text(people[uid]?['name'] ?? 'Account'),
                  trailing: TextButton(
                      onPressed: () => run(() => chat.setBlocked(uid, false)),
                      child: const Text('Unblock')))
          ]),
      const ListTile(
          leading: Icon(Icons.privacy_tip_outlined),
          title: Text('Privacy'),
          subtitle: Text(
              'Only encrypted notes use a shared secret key. Ordinary messages and files are readable by the backend. Group members can see previous messages.')),
      const ListTile(
          leading: Icon(Icons.logout),
          title: Text('Sign out'),
          onTap: signOutSafely)
    ]);
  }

  Widget updates(Map<String, Data> all, Set<String> blocked) {
    final ids = all.keys
        .where(
            (id) => !blocked.contains(id) && recent(all[id]?['statusAt'], 1440))
        .toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
          child: ListTile(
              leading: const Icon(Icons.add_circle),
              title: const Text('Share a 24-hour update'),
              subtitle: const Text(
                  'Text visible to all unblocked signed-in accounts. A new update replaces the last one.'),
              onTap: () async {
                final value = await prompt(context, 'Your update', 480);
                if (value != null) await run(() => chat.postStatus(value));
              })),
      ListTile(
          leading: const Icon(Icons.perm_media_outlined),
          title: const Text('Share a photo or short MP4'),
          subtitle: const Text(
              'Visible for 24 hours to unblocked accounts. Up to 768 KB. Replaces your previous update.'),
          onTap: () => run(() async {
                final f = await pick(true);
                if (f == null || !mounted) return;
                if (f.kind == 'pdf' || f.bytes.length > partSize) {
                  toast(context, 'Choose a photo or MP4 under 768 KB.');
                  return;
                }
                if (await preview(context, f, true)) {
                  await chat.postStatus(f.name, f);
                }
              })),
      for (final id in ids)
        Card(
            child: ListTile(
                leading: avatar(all[id]!),
                title: Text(all[id]!['name']),
                subtitle: Text(clock(context, all[id]!['statusAt'])),
                trailing: id == chat.me
                    ? IconButton(
                        tooltip: 'Remove update',
                        icon: const Icon(Icons.close),
                        onPressed: () => run(() => chat.postStatus(null)))
                    : null,
                onTap: () => run(() async {
                      final d = await chat.profiles
                          .doc(id)
                          .collection('status')
                          .doc('current')
                          .get();
                      if (!mounted || !d.exists) return;
                      final value = d.data()!;
                      if (!recent(value['created'], 1440)) return;
                      if (value['kind'] != null) {
                        await preview(
                            context,
                            (
                              kind: value['kind'] as String,
                              bytes: (value['bytes'] as Blob).bytes,
                              name: all[id]!['name'] as String
                            ),
                            false);
                        return;
                      }
                      await showDialog<void>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                                  title: Text(all[id]!['name']),
                                  content: SingleChildScrollView(
                                      child: Text(d.data()!['text'],
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .headlineSmall)),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        child: const Text('Close'))
                                  ]));
                    }))),
      if (ids.isEmpty) const Center(child: Text('No updates today'))
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final bn = context.watch<ThemeProvider>().bangla;
    final labels = bn ? ['চ্যাট', 'মানুষ', 'আপডেট', 'প্রোফাইল'] : titles;
    return Scaffold(
        appBar: AppBar(
            leading: tab == 0
                ? Icon(Icons.forum_rounded,
                    color: Theme.of(context).colorScheme.primary)
                : null,
            title: Text(
                tab == 0 ? (bn ? 'কথা বার্তা' : 'Kotha Barta') : labels[tab],
                style:
                    const TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
            actions: [
              if (tab < 2)
                PopupMenuButton<bool>(
                    tooltip: 'Group options',
                    icon: const Icon(Icons.group_add_outlined),
                    onSelected: group,
                    itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: false, child: Text('Create group')),
                          PopupMenuItem(
                              value: true, child: Text('Join with code'))
                        ]),
              IconButton(
                  tooltip: 'Toggle theme',
                  onPressed: context.read<ThemeProvider>().toggleTheme,
                  icon: const Icon(Icons.contrast)),
              const IconButton(
                  tooltip: 'Sign out',
                  onPressed: signOutSafely,
                  icon: Icon(Icons.logout))
            ]),
        bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: select,
            destinations: [
              for (int i = 0; i < 4; i++)
                NavigationDestination(
                    label: labels[i],
                    icon: Icon([
                      Icons.chat_bubble_outline,
                      Icons.people_outline,
                      Icons.auto_awesome_outlined,
                      Icons.account_circle_outlined
                    ][i]))
            ]),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: StreamBuilder(
                        stream: people,
                        builder: (_, p) => StreamBuilder(
                            stream: threads,
                            builder: (_, t) => StreamBuilder(
                                stream: blocks,
                                builder: (_, b) => StreamBuilder(
                                    stream: prefs,
                                    builder: (_, s) => StreamBuilder(
                                        stream: invites,
                                        builder: (_, i) {
                                          final streams = [p, t, b, s, i];
                                          if (streams.any((e) => e.hasError)) {
                                            return const Center(
                                                child: Text(
                                                    'Unable to open inbox. Check your connection.'));
                                          }
                                          if (streams.any((e) => !e.hasData)) {
                                            return const Center(
                                                child:
                                                    CircularProgressIndicator());
                                          }
                                          final people = {
                                            for (final d in p.data!.docs)
                                              d.id: d.data()
                                          };
                                          final mine = people[chat.me];
                                          if (mine == null) {
                                            return Center(
                                                child: FilledButton.icon(
                                                    onPressed: () => edit({}),
                                                    icon: const Icon(
                                                        Icons.person_add_alt),
                                                    label: const Text(
                                                        'Choose your display name')));
                                          }
                                          final pref = s.data!.data() ?? {};
                                          final blocked = b.data!.docs
                                              .map((d) => d.id)
                                              .toSet();
                                          observe(t.data!.docs, blocked, pref,
                                              people);
                                          final incoming = {
                                            for (final d in i.data!.docs)
                                              d.id: d.data()['accepted'] == true
                                          };
                                          sharing = pref['presence'] == true;
                                          if (!ready) {
                                            ready = true;
                                            beat();
                                          }
                                          if (tab == 3) {
                                            return profilePane(
                                                mine, pref, blocked, people);
                                          }
                                          if (tab == 2) {
                                            return updates(people, blocked);
                                          }
                                          final chats = <String, Data>{};
                                          for (final doc in t.data!.docs) {
                                            final r = doc.data();
                                            if (isGroup(doc.id)) {
                                              chats[doc.id] = r;
                                              continue;
                                            }
                                            for (final uid
                                                in r['members'] as List) {
                                              if (uid != chat.me) {
                                                chats[uid] = r;
                                              }
                                            }
                                          }
                                          bool flag(String k, String id) =>
                                              pref[k]?.contains(id) == true;
                                          bool unread(String id) {
                                            final r = chats[id];
                                            return hasUnread(
                                                r?['sender'],
                                                chat.me,
                                                r?['last'],
                                                r?['seen']?[chat.me]);
                                          }

                                          String name(String id) =>
                                              people[id]?['name'] ??
                                              chats[id]?['title'] ??
                                              'Account';
                                          int time(String id) =>
                                              chats[id]?['updated']
                                                  ?.millisecondsSinceEpoch ??
                                              0;
                                          final all = {
                                            ...people.keys,
                                            if (tab == 0) ...chats.keys
                                          }
                                            ..remove(chat.me)
                                            ..removeAll(blocked);
                                          final ids = all.where((id) {
                                            if (query.isNotEmpty &&
                                                !("${name(id)} @${people[id]?['handle'] ?? ''}")
                                                    .toLowerCase()
                                                    .contains(query)) {
                                              return false;
                                            }
                                            if (tab == 1) {
                                              return chip == 0 ||
                                                  (chip == 1 &&
                                                      incoming[id] == false) ||
                                                  (chip == 2 &&
                                                      incoming[id] == true);
                                            }
                                            if (flag('archive', id) !=
                                                (chip == 3)) return false;
                                            return chip == 0 ||
                                                chip == 3 ||
                                                (chip == 1 && unread(id)) ||
                                                (chip == 2 && isGroup(id));
                                          }).toList()
                                            ..sort((a, b) {
                                              if (flag('pin', a) !=
                                                  flag('pin', b)) {
                                                return flag('pin', a) ? -1 : 1;
                                              }
                                              return time(a) == time(b)
                                                  ? name(a).compareTo(name(b))
                                                  : time(b).compareTo(time(a));
                                            });
                                          final tabs = tab == 0
                                              ? (bn
                                                  ? [
                                                      'সব',
                                                      'অপঠিত',
                                                      'গ্রুপ',
                                                      'আর্কাইভ'
                                                    ]
                                                  : [
                                                      'All',
                                                      'Unread',
                                                      'Groups',
                                                      'Archived'
                                                    ])
                                              : [
                                                  'Everyone',
                                                  'Requests',
                                                  'Accepted'
                                                ];
                                          return Column(children: [
                                            Padding(
                                                padding: const EdgeInsets.fromLTRB(
                                                    16, 6, 16, 10),
                                                child: TextField(
                                                    controller: filter,
                                                    decoration: InputDecoration(
                                                        hintText: bn
                                                            ? 'নাম বা ইউজারনেম খুঁজুন'
                                                            : 'Search people or @username',
                                                        prefixIcon: const Icon(
                                                            Icons.search),
                                                        suffixIcon: query
                                                                .isEmpty
                                                            ? null
                                                            : IconButton(
                                                                icon: const Icon(
                                                                    Icons
                                                                        .clear),
                                                                onPressed: () {
                                                                  filter
                                                                      .clear();
                                                                  setState(() =>
                                                                      query =
                                                                          '');
                                                                }),
                                                        filled: true,
                                                        border: OutlineInputBorder(
                                                            borderSide:
                                                                BorderSide.none,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                    30))),
                                                    onChanged: (v) => setState(
                                                        () => query = v
                                                            .trim()
                                                            .toLowerCase()))),
                                            SizedBox(
                                                height: 46,
                                                child: ListView(
                                                    scrollDirection:
                                                        Axis.horizontal,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 16),
                                                    children: [
                                                      for (int j = 0;
                                                          j < tabs.length;
                                                          j++)
                                                        Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                                    right: 7),
                                                            child: ChoiceChip(
                                                                showCheckmark:
                                                                    false,
                                                                label: Text(
                                                                    tabs[j]),
                                                                selected:
                                                                    j == chip,
                                                                onSelected: (_) =>
                                                                    setState(() =>
                                                                        chip =
                                                                            j)))
                                                    ])),
                                            if (tab == 0 &&
                                                chip == 0 &&
                                                query.isEmpty)
                                              Padding(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                          20, 12, 20, 4),
                                                  child: Row(children: [
                                                    Text(
                                                        bn
                                                            ? 'সাম্প্রতিক ও পরিচিত'
                                                            : 'Recent & contacts',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .titleMedium),
                                                    const Spacer(),
                                                    TextButton(
                                                        onPressed: () =>
                                                            group(false),
                                                        child: Text(bn
                                                            ? 'নতুন গ্রুপ'
                                                            : 'New group'))
                                                  ])),
                                            Expanded(
                                                child: ids.isEmpty
                                                    ? Center(
                                                        child: Text(query
                                                                .isEmpty
                                                            ? 'Nothing here yet'
                                                            : 'No matches'))
                                                    : ListView.builder(
                                                        itemCount: ids.length,
                                                        itemBuilder:
                                                            (ctx, index) {
                                                          final id = ids[index],
                                                              r = chats[id],
                                                              g = isGroup(id),
                                                              person =
                                                                  people[id] ??
                                                                      {};
                                                          final active = recent(
                                                              person['active'],
                                                              4);
                                                          final label = g
                                                              ? '${r!['members'].length} members'
                                                              : person['handle'] !=
                                                                      null
                                                                  ? '@${person['handle']}'
                                                                  : person[
                                                                          'bio'] ??
                                                                      '';
                                                          final subtitle = unread(
                                                                  id)
                                                              ? 'New message'
                                                              : r != null
                                                                  ? 'Open conversation'
                                                                  : 'Start a chat';
                                                          final choices =
                                                              <String, String>{
                                                            if (!g &&
                                                                incoming[id] ==
                                                                    false)
                                                              'accept':
                                                                  'Accept request',
                                                            if (!g &&
                                                                incoming[id] ==
                                                                    false)
                                                              'decline':
                                                                  'Decline request',
                                                            if (!g &&
                                                                !incoming
                                                                    .containsKey(
                                                                        id))
                                                              'invite':
                                                                  'Send friend request',
                                                            'pin': flag(
                                                                    'pin', id)
                                                                ? 'Unpin'
                                                                : 'Pin chat',
                                                            'archive': flag(
                                                                    'archive',
                                                                    id)
                                                                ? 'Unarchive'
                                                                : 'Archive',
                                                            'mute': flag(
                                                                    'mute', id)
                                                                ? 'Unmute'
                                                                : 'Mute in-app alerts',
                                                            if (!g)
                                                              'block': 'Block',
                                                            if (!g)
                                                              'report':
                                                                  'Report account'
                                                          };
                                                          return ListTile(
                                                              contentPadding:
                                                                  const EdgeInsets
                                                                      .only(
                                                                      left: 16,
                                                                      right: 4),
                                                              leading: g
                                                                  ? const CircleAvatar(
                                                                      radius:
                                                                          25,
                                                                      child: Icon(
                                                                          Icons
                                                                              .groups))
                                                                  : Badge(
                                                                      isLabelVisible:
                                                                          active,
                                                                      backgroundColor:
                                                                          Colors
                                                                              .green,
                                                                      child: avatar(
                                                                          person)),
                                                              title: Row(
                                                                  children: [
                                                                    if (flag(
                                                                        'pin',
                                                                        id))
                                                                      const Icon(
                                                                          Icons
                                                                              .push_pin,
                                                                          size:
                                                                              15),
                                                                    Expanded(
                                                                        child: Text(
                                                                            name(
                                                                                id),
                                                                            maxLines:
                                                                                1,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style: TextStyle(fontWeight: unread(id) ? FontWeight.w900 : FontWeight.w600))),
                                                                    if (flag(
                                                                        'mute',
                                                                        id))
                                                                      const Icon(
                                                                          Icons
                                                                              .volume_off,
                                                                          size:
                                                                              16),
                                                                    Text(
                                                                        clock(
                                                                            context,
                                                                            r?[
                                                                                'updated']),
                                                                        style: Theme.of(context)
                                                                            .textTheme
                                                                            .labelSmall)
                                                                  ]),
                                                              subtitle: Text(
                                                                  [
                                                                    if (tab ==
                                                                            1 &&
                                                                        incoming[id] ==
                                                                            false)
                                                                      'Friend request',
                                                                    if (tab ==
                                                                            1 &&
                                                                        incoming[id] ==
                                                                            true)
                                                                      'Connected',
                                                                    if (active)
                                                                      'Active recently',
                                                                    if (label
                                                                        .isNotEmpty)
                                                                      label,
                                                                    subtitle
                                                                  ].join(' · '),
                                                                  maxLines: 2,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis),
                                                              trailing: Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    if (unread(
                                                                        id))
                                                                      Icon(
                                                                          Icons
                                                                              .circle,
                                                                          size:
                                                                              10,
                                                                          color: Theme.of(context)
                                                                              .colorScheme
                                                                              .primary),
                                                                    PopupMenuButton<
                                                                            String>(
                                                                        itemBuilder:
                                                                            (_) =>
                                                                                [
                                                                                  for (final e in choices.entries) PopupMenuItem(value: e.key, child: Text(e.value))
                                                                                ],
                                                                        onSelected: (key) =>
                                                                            run(() async {
                                                                              final req = chat.profile.collection('invites').doc(id);
                                                                              if (key == 'block') {
                                                                                await chat.setBlocked(id, true);
                                                                              } else if (key == 'invite') {
                                                                                await chat.profiles.doc(id).collection('invites').doc(chat.me).set({
                                                                                  'accepted': false,
                                                                                  'from': chat.me
                                                                                });
                                                                                if (context.mounted) toast(context, 'Request sent');
                                                                              } else if (key == 'decline') {
                                                                                await req.delete();
                                                                              } else if (key == 'accept') {
                                                                                await req.update({
                                                                                  'accepted': true
                                                                                });
                                                                              } else if (key == 'report') {
                                                                                final reason = await prompt(context, 'Report account', 180);
                                                                                if (reason != null) await chat.report(id, reason);
                                                                              } else {
                                                                                await chat.preference(key, id, !flag(key, id));
                                                                              }
                                                                            }))
                                                                  ]),
                                                              onTap: () {
                                                                ScaffoldMessenger.of(
                                                                        context)
                                                                    .removeCurrentSnackBar();
                                                                Navigator.push(
                                                                    context,
                                                                    MaterialPageRoute(
                                                                        builder: (_) => ChatPage(
                                                                            name: name(
                                                                                id),
                                                                            peer:
                                                                                id,
                                                                            people:
                                                                                people,
                                                                            lite:
                                                                                pref['lite'] == true)));
                                                              });
                                                        }))
                                          ]);
                                        })))))))));
  }
}
