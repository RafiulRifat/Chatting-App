import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'media.dart';
import 'calls.dart';
import 'sealed.dart';
import 'tools.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/chat/chat_service.dart';
import '../models/thread.dart';

class ChatPage extends StatefulWidget {
  final String name, peer;
  final Map<String, Data> people;
  final bool lite;
  const ChatPage(
      {super.key,
      required this.name,
      required this.peer,
      required this.people,
      required this.lite});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final chat = ChatService();
  final input = TextEditingController();
  final scroll = ScrollController();
  int limit = 40;
  late var history = chat.history(widget.peer, limit);
  late final thread = chat.room(widget.peer).snapshots();
  String? reply, marked;
  String search = '';
  bool searching = false;
  final failed = <String, ({String text, String? quote, Attachment? file})>{};
  final stars = <String>{}, hidden = <String>{};
  bool onlyStars = false, mediaOnly = false;
  SharedPreferences? local;
  Timer? draftTimer, typingTimer, refresh;
  DateTime? lastTyped;
  String? replying;
  String get storage => 'kb.${chat.me}.${widget.peer}';
  late final typing = chat.room(widget.peer).collection('typing').snapshots();
  bool get group => isGroup(widget.peer);
  @override
  void initState() {
    super.initState();
    limit = widget.lite ? 15 : 40;
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      local = p;
      setState(() {
        stars.addAll(p.getStringList('$storage.stars') ?? []);
        hidden.addAll(p.getStringList('$storage.hidden') ?? []);
        if (input.text.isEmpty) {
          input.text = p.getString('$storage.draft') ?? '';
        }
      });
    });
    refresh = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted) setState(() {});
    });
  }

  void stopTyping() {
    typingTimer?.cancel();
    if (lastTyped != null) {
      lastTyped = null;
      chat.typing(widget.peer, false).catchError((Object _) {});
    }
  }

  void composing(String v) {
    draftTimer?.cancel();
    draftTimer = Timer(const Duration(milliseconds: 450),
        () => local?.setString('$storage.draft', v));
    if (v.isEmpty) {
      stopTyping();
      return;
    }
    if (lastTyped == null ||
        DateTime.now().difference(lastTyped!).inSeconds >= 4) {
      lastTyped = DateTime.now();
      chat.typing(widget.peer, true).catchError((Object _) {});
    }
    typingTimer?.cancel();
    typingTimer = Timer(const Duration(seconds: 5), stopTyping);
  }

  Future<void> attach(bool voice) async {
    try {
      if (!mounted) return;
      final task = voice
          ? showDialog<Attachment>(
              context: context, builder: (_) => const VoiceNote())
          : pick(widget.lite);
      final file = await task;
      if (!mounted) return;
      if (file == null) return;
      if (await preview(context, file, true) && mounted) {
        send(chat.messages(widget.peer).doc().id, file.name, reply, file);
        setState(() => reply = null);
      }
    } catch (_) {
      if (mounted) {
        toast(context,
            'Use a JPG or PNG up to 8 MB, or an MP4 or PDF up to 3 MB.');
      }
    }
  }

  Future<void> manage() async {
    final room = chat.room(widget.peer);
    final Data? data;
    try {
      data = (await room.get()).data();
    } catch (_) {
      if (mounted) warn();
      return;
    }
    if (!mounted || data == null) return;
    final String groupTitle = data['title'];
    final String ownerId = data['owner'];
    final owner = data['owner'] == chat.me;
    final ids = List<String>.from(data['members']);
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(groupTitle),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text(
                      'Anyone with this code can join and read earlier messages. Share it privately.'),
                  SelectableText(widget.peer),
                  TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: widget.peer));
                        if (ctx.mounted) toast(ctx, 'Invite code copied');
                      },
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy invite code')),
                  for (final id in ids)
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(widget.people[id]?['name'] ?? 'Member'),
                        subtitle: Text(ownerId == id ? 'Owner' : 'Member'),
                        trailing: owner && id != chat.me
                            ? PopupMenuButton<String>(
                                onSelected: (v) async {
                                  if (await confirm(
                                      ctx,
                                      v == 'transfer'
                                          ? 'Transfer group ownership?'
                                          : 'Remove this member and block this account from rejoining?')) {
                                    try {
                                      if (v == 'transfer') {
                                        await room.update({'owner': id});
                                      } else {
                                        final batch = chat.db.batch();
                                        batch.update(room, {
                                          'members':
                                              FieldValue.arrayRemove([id])
                                        });
                                        batch.set(
                                            room.collection('excluded').doc(id),
                                            {
                                              'at': FieldValue.serverTimestamp()
                                            });
                                        await batch.commit();
                                      }
                                      if (ctx.mounted) Navigator.pop(ctx);
                                    } catch (_) {
                                      warn();
                                    }
                                  }
                                },
                                itemBuilder: (_) => const [
                                      PopupMenuItem(
                                          value: 'transfer',
                                          child: Text('Make owner')),
                                      PopupMenuItem(
                                          value: 'remove',
                                          child: Text('Remove'))
                                    ])
                            : null),
                  if (owner)
                    StreamBuilder<QuerySnapshot<Data>>(
                      stream: room.collection('excluded').snapshots(),
                      builder: (ctx, snapshot) => Column(children: [
                        if (snapshot.hasError)
                          const Text('Could not load removed members.'),
                        for (final entry in snapshot.data?.docs ??
                            <QueryDocumentSnapshot<Data>>[])
                          ListTile(
                            title: Text(
                                widget.people[entry.id]?['name'] ?? entry.id),
                            subtitle: const Text('Removed'),
                            trailing: TextButton(
                              onPressed: () async {
                                if (!await confirm(ctx,
                                    'Allow this account to join again using the code?')) {
                                  return;
                                }
                                try {
                                  await entry.reference.delete();
                                } catch (_) {
                                  if (mounted) warn();
                                }
                              },
                              child: const Text('Allow rejoin'),
                            ),
                          )
                      ]),
                    )
                ])),
                actions: [
                  if (owner)
                    TextButton(
                        onPressed: () async {
                          final v = await prompt(ctx, 'Rename group', 48);
                          if (v != null) {
                            try {
                              await room.update({'title': v});
                              if (ctx.mounted) Navigator.pop(ctx);
                            } catch (_) {
                              warn();
                            }
                          }
                        },
                        child: const Text('Rename')),
                  if (!owner)
                    TextButton(
                        onPressed: () async {
                          if (await confirm(ctx, 'Leave this group?')) {
                            try {
                              await room.update({
                                'members': FieldValue.arrayRemove([chat.me])
                              });
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) Navigator.pop(context);
                            } catch (_) {
                              warn();
                            }
                          }
                        },
                        child: const Text('Leave group')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'))
                ]));
  }

  Future<void> forward(String text) async {
    final id = await showDialog<String>(
        context: context,
        builder: (ctx) =>
            SimpleDialog(title: const Text('Forward message'), children: [
              for (final e in widget.people.entries)
                if (e.key != chat.me && e.key != widget.peer)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, e.key),
                      child: Text(e.value['name']))
            ]));
    if (id != null &&
        mounted &&
        await confirm(context, 'Forward to ${widget.people[id]?['name']}?')) {
      await chat.send(id, chat.messages(id).doc().id, text, null);
      if (mounted) toast(context, 'Forwarded');
    }
  }

  @override
  void dispose() {
    refresh?.cancel();
    draftTimer?.cancel();
    stopTyping();
    local?.setString('$storage.draft', input.text);
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void warn() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update message.')));
    }
  }

  Future<void> send(String id, String text, String? quote,
      [Attachment? file]) async {
    try {
      await chat.send(widget.peer, id, text, quote, file);
    } catch (_) {
      if (mounted) {
        setState(() => failed[id] = (text: text, quote: quote, file: file));
      }
    }
  }

  void submit() {
    final text = validatedText(input.text);
    if (text == null) return;
    send(chat.messages(widget.peer).doc().id, text, reply);
    stopTyping();
    draftTimer?.cancel();
    local?.remove('$storage.draft');
    input.clear();
    setState(() {
      reply = null;
      search = '';
      searching = false;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> action(Doc d, String choice) async {
    final data = d.data();
    try {
      switch (choice) {
        case 'Star':
          setState(() {
            if (!stars.remove(d.id)) stars.add(d.id);
          });
          await local?.setStringList('$storage.stars', stars.toList());
          return;
        case 'Hide here':
          setState(() => hidden.add(d.id));
          await local?.setStringList('$storage.hidden', hidden.toList());
          return;
        case 'Forward':
          await forward(data['message']);
          return;
        case 'Report':
          if (await confirm(
              context, 'Send the text of this message to moderators?')) {
            await chat.report(
                d.reference.path, 'Reported message', data['message']);
            if (mounted) toast(context, 'Report submitted');
          }
          return;
        case 'Reply':
          replying = data['message'];
          setState(() => reply = d.id);
          return;
        case 'Copy':
          await Clipboard.setData(ClipboardData(text: data['message']));
          return;
        case 'Edit':
          final text = await showDialog<String>(
              context: context,
              builder: (ctx) {
                String draft = data['message'];
                return AlertDialog(
                    title: const Text('Edit message'),
                    content: TextFormField(
                        initialValue: draft,
                        onChanged: (v) => draft = v,
                        maxLength: 2000,
                        maxLines: 4),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () =>
                              Navigator.pop(ctx, validatedText(draft)),
                          child: const Text('Save'))
                    ]);
              });
          if (text != null) await chat.edit(d, text);
          return;
        case 'Delete':
          final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                      title: const Text('Delete for everyone?'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Cancel')),
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Delete'))
                      ]));
          if (ok == true) await chat.edit(d, null);
          return;
        default:
          await chat.react(
              d, data['reactions']?[chat.me] == choice ? null : choice);
      }
    } catch (_) {
      warn();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: searching
              ? TextField(
                  autofocus: true,
                  decoration:
                      const InputDecoration(hintText: 'Search loaded messages'),
                  onChanged: (s) => setState(() => search = s.toLowerCase()))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  StreamBuilder(
                      stream: thread,
                      builder: (_, r) => Text(
                          r.data?.data()?['title'] ?? widget.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis)),
                  StreamBuilder(
                      stream: typing,
                      builder: (_, t) {
                        final active = t.data?.docs
                                .where((d) =>
                                    d.id != chat.me &&
                                    d.data()['at'] is Timestamp &&
                                    DateTime.now()
                                            .difference(
                                                (d.data()['at'] as Timestamp)
                                                    .toDate())
                                            .inSeconds <
                                        8)
                                .toList() ??
                            [];
                        return Text(
                            active.isEmpty
                                ? (group ? 'Group chat' : 'Direct chat')
                                : '${widget.people[active.first.id]?['name'] ?? 'Someone'} is typing…',
                            style: Theme.of(context).textTheme.labelSmall,
                            maxLines: 1);
                      })
                ]),
          actions: [
            if (!group && !searching)
              IconButton(
                  tooltip: 'Voice call',
                  icon: const Icon(Icons.call_outlined),
                  onPressed: () =>
                      dial(context, chat, widget.peer, widget.name, false)),
            if (!group && !searching)
              IconButton(
                  tooltip: 'Video call',
                  icon: const Icon(Icons.videocam_outlined),
                  onPressed: () =>
                      dial(context, chat, widget.peer, widget.name, true)),
            PopupMenuButton<String>(
                itemBuilder: (_) => [
                      if (!group)
                        const PopupMenuItem(
                            value: 'sealed',
                            child: Text('Send encrypted note')),
                      if (group)
                        const PopupMenuItem(
                            value: 'group', child: Text('Manage group')),
                      PopupMenuItem(
                          value: 'stars',
                          child: Text(
                              onlyStars ? 'All messages' : 'Starred messages')),
                      PopupMenuItem(
                          value: 'media',
                          child: Text(
                              mediaOnly ? 'All messages' : 'Shared media')),
                      const PopupMenuItem(
                          value: 'latest', child: Text('Jump to latest')),
                      if (hidden.isNotEmpty)
                        const PopupMenuItem(
                            value: 'restore',
                            child: Text('Restore hidden messages'))
                    ],
                onSelected: (v) async {
                  try {
                    if (v == 'sealed') {
                      final ref = chat.messages(widget.peer).doc();
                      final value = await showDialog<String>(
                          context: context,
                          builder: (_) => PrivateNote(ref.path));
                      if (mounted && value != null) {
                        await send(ref.id, value, null);
                      }
                      return;
                    }
                    if (v == 'group') {
                      await manage();
                      return;
                    }
                    if (v == 'restore') {
                      hidden.clear();
                      await local?.remove('$storage.hidden');
                    }
                    if (!mounted) return;
                    setState(() {
                      onlyStars = v == 'stars' && !onlyStars;
                      mediaOnly = v == 'media' && !mediaOnly;
                    });
                    if (v == 'latest' && scroll.hasClients) scroll.jumpTo(0);
                  } catch (_) {
                    warn();
                  }
                }),
            IconButton(
                tooltip: 'Search messages',
                icon: Icon(searching ? Icons.close : Icons.search),
                onPressed: () => setState(() {
                      searching = !searching;
                      search = '';
                    }))
          ]),
      body: SafeArea(
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(children: [
                    Expanded(
                        child: StreamBuilder(
                            stream: thread,
                            builder: (context, room) => StreamBuilder(
                                stream: history,
                                builder: (context, s) {
                                  if (s.hasError || room.hasError) {
                                    return const Center(
                                        child: Text(
                                            'Chat unavailable. Check connection or permissions.'));
                                  }
                                  if (!s.hasData) {
                                    return const Center(
                                        child: CircularProgressIndicator());
                                  }
                                  final all = s.data!.docs;
                                  final byId = {
                                    for (final d in all) d.id: d.data()
                                  };
                                  final info = room.data?.data();
                                  final latest = info?['last'] as String?;
                                  if (!searching &&
                                      !onlyStars &&
                                      !mediaOnly &&
                                      (!scroll.hasClients ||
                                          scroll.offset < 60) &&
                                      WidgetsBinding.instance.lifecycleState ==
                                          AppLifecycleState.resumed &&
                                      ModalRoute.of(context)?.isCurrent ==
                                          true &&
                                      latest != null &&
                                      byId.containsKey(latest) &&
                                      info?['sender'] != chat.me &&
                                      marked != latest &&
                                      info?['seen']?[chat.me] != latest) {
                                    marked = latest;
                                    chat
                                        .seen(widget.peer, latest)
                                        .catchError((Object _) {
                                      marked = null;
                                    });
                                  }
                                  final docs = all
                                      .where((d) =>
                                          !hidden.contains(d.id) &&
                                          (!onlyStars ||
                                              stars.contains(d.id)) &&
                                          (!mediaOnly ||
                                              (d.data()['kind'] != null &&
                                                  d.data()['deleted'] != true)))
                                      .where((d) =>
                                          search.isEmpty ||
                                          (d.data()['message'] as String)
                                              .toLowerCase()
                                              .contains(search))
                                      .toList();
                                  if (docs.isEmpty && all.length < limit) {
                                    return Center(
                                        child: Text(search.isEmpty
                                            ? 'Start a conversation'
                                            : 'No matches'));
                                  }
                                  return ListView.builder(
                                      reverse: true,
                                      controller: scroll,
                                      padding: const EdgeInsets.all(12),
                                      itemCount: docs.length +
                                          (all.length == limit ? 1 : 0),
                                      itemBuilder: (context, i) {
                                        if (i == docs.length) {
                                          return TextButton(
                                              onPressed: () => setState(() {
                                                    limit +=
                                                        widget.lite ? 15 : 40;
                                                    history = chat.history(
                                                        widget.peer, limit);
                                                  }),
                                              child: const Text(
                                                  'Load older messages'));
                                        }
                                        final d = docs[i], data = d.data();
                                        final mine =
                                                data['senderID'] == chat.me,
                                            deleted = data['deleted'] == true;
                                        final colors =
                                            Theme.of(context).colorScheme;
                                        final DateTime? date =
                                            data['timestamp']?.toDate();
                                        final quote = byId[data['reply']];
                                        final status = d
                                                .metadata.hasPendingWrites
                                            ? 'Sending…'
                                            : mine &&
                                                    info?['seen']
                                                            ?[widget.peer] ==
                                                        d.id
                                                ? 'Seen'
                                                : mine &&
                                                        info?['delivered']?[
                                                                widget.peer] ==
                                                            d.id
                                                    ? 'Delivered'
                                                    : mine
                                                        ? 'Sent'
                                                        : '';
                                        return GestureDetector(
                                            onHorizontalDragEnd: deleted
                                                ? null
                                                : (event) {
                                                    if ((event.primaryVelocity ??
                                                            0) >
                                                        180) action(d, 'Reply');
                                                  },
                                            child: Align(
                                                alignment: mine
                                                    ? Alignment.centerRight
                                                    : Alignment.centerLeft,
                                                child: Container(
                                                    constraints: BoxConstraints(
                                                        maxWidth:
                                                            MediaQuery.sizeOf(context)
                                                                    .width *
                                                                .81),
                                                    margin:
                                                        const EdgeInsets.symmetric(
                                                            vertical: 4),
                                                    padding:
                                                        const EdgeInsets.fromLTRB(
                                                            14, 8, 6, 8),
                                                    decoration: BoxDecoration(
                                                        color: mine
                                                            ? colors
                                                                .primaryContainer
                                                            : colors
                                                                .surfaceContainerHighest,
                                                        borderRadius: BorderRadius.only(
                                                            topLeft:
                                                                const Radius.circular(20),
                                                            topRight: const Radius.circular(20),
                                                            bottomLeft: Radius.circular(mine ? 20 : 4),
                                                            bottomRight: Radius.circular(mine ? 4 : 20))),
                                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                                      Flexible(
                                                          child: Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              children: [
                                                            if (group && !mine)
                                                              Text(
                                                                  widget.people[
                                                                              data['senderID']]
                                                                          ?[
                                                                          'name'] ??
                                                                      'Member',
                                                                  style: const TextStyle(
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .bold)),
                                                            if (stars
                                                                .contains(d.id))
                                                              const Icon(
                                                                  Icons.star,
                                                                  size: 15),
                                                            if (!deleted &&
                                                                data['kind'] !=
                                                                    null)
                                                              MediaButton(d),
                                                            if (!deleted &&
                                                                data['reply'] !=
                                                                    null)
                                                              Text(
                                                                  quote == null
                                                                      ? '↪ Earlier message'
                                                                      : quote['deleted'] ==
                                                                              true
                                                                          ? '↪ Deleted'
                                                                          : "↪ ${quote['message']}",
                                                                  maxLines: 2,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style: Theme.of(
                                                                          context)
                                                                      .textTheme
                                                                      .bodySmall),
                                                            if (!deleted &&
                                                                !group &&
                                                                (data['message']
                                                                        as String)
                                                                    .startsWith(
                                                                        sealedPrefix))
                                                              TextButton.icon(
                                                                  onPressed: () => showDialog<void>(
                                                                      context:
                                                                          context,
                                                                      builder: (_) => PrivateNote(
                                                                          d.reference
                                                                              .path,
                                                                          message: data[
                                                                              'message'])),
                                                                  icon: const Icon(
                                                                      Icons.lock_outline),
                                                                  label: const Text('Open encrypted note'))
                                                            else
                                                              Text(deleted ? 'Message deleted' : data['message'], style: const TextStyle(fontSize: 16)),
                                                            if (!deleted &&
                                                                data['reactions'] !=
                                                                    null)
                                                              Text((data['reactions']
                                                                      as Map)
                                                                  .values
                                                                  .join(' ')),
                                                            Text(
                                                                [
                                                                  if (date !=
                                                                      null)
                                                                    MaterialLocalizations.of(
                                                                            context)
                                                                        .formatShortDate(
                                                                            date),
                                                                  if (date !=
                                                                      null)
                                                                    TimeOfDay.fromDateTime(
                                                                            date)
                                                                        .format(
                                                                            context),
                                                                  if (!deleted &&
                                                                      data['edited'] !=
                                                                          null)
                                                                    'Edited',
                                                                  if (status
                                                                      .isNotEmpty)
                                                                    status
                                                                ].join(' · '),
                                                                style: Theme.of(
                                                                        context)
                                                                    .textTheme
                                                                    .labelSmall)
                                                          ])),
                                                      if (!deleted)
                                                        PopupMenuButton<String>(
                                                            tooltip:
                                                                'Message actions',
                                                            onSelected: (v) =>
                                                                action(d, v),
                                                            itemBuilder:
                                                                (_) => [
                                                                      for (final v
                                                                          in [
                                                                        'Reply',
                                                                        'Copy',
                                                                        'Star',
                                                                        'Hide here',
                                                                        if (!mine)
                                                                          'Report',
                                                                        if (data['kind'] ==
                                                                            null)
                                                                          if (!(data['message'] as String)
                                                                              .startsWith(sealedPrefix))
                                                                            'Forward',
                                                                        '❤️',
                                                                        '👍',
                                                                        '😂',
                                                                        if (mine) ...[
                                                                          if (data['kind'] ==
                                                                              null)
                                                                            if (!(data['message'] as String).startsWith(sealedPrefix))
                                                                              'Edit',
                                                                          'Delete'
                                                                        ]
                                                                      ])
                                                                        PopupMenuItem(
                                                                            value:
                                                                                v,
                                                                            child:
                                                                                Text(v))
                                                                    ])
                                                    ]))));
                                      });
                                }))),
                    if (failed.isNotEmpty)
                      ListTile(
                          title: Text('Failed: ${failed.values.first.text}',
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          leading: IconButton(
                              icon: const Icon(Icons.close),
                              tooltip: 'Dismiss',
                              onPressed: () => setState(
                                  () => failed.remove(failed.keys.first))),
                          trailing: TextButton(
                              onPressed: () {
                                final id = failed.keys.first;
                                final item = failed.remove(id)!;
                                setState(() {});
                                send(id, item.text, item.quote, item.file);
                              },
                              child: const Text('Retry'))),
                    if (reply != null)
                      ListTile(
                          title: Text('↪ ${replying ?? ''}',
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: IconButton(
                              onPressed: () => setState(() => reply = null),
                              icon: const Icon(Icons.close))),
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          PopupMenuButton<String>(
                              tooltip: 'Attach',
                              icon: const Icon(Icons.add_circle_outline),
                              itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'file',
                                        child: Text('Photo, MP4 or PDF')),
                                    PopupMenuItem(
                                        value: 'voice',
                                        child: Text('Voice note')),
                                    PopupMenuItem(
                                        value: 'emoji', child: Text('Emoji'))
                                  ],
                              onSelected: (v) async {
                                if (v != 'emoji') {
                                  await attach(v == 'voice');
                                  return;
                                }
                                final symbol =
                                    await showModalBottomSheet<String>(
                                        context: context,
                                        builder: (ctx) => SafeArea(
                                                child: Wrap(children: [
                                              for (final symbol in [
                                                '😀',
                                                '😍',
                                                '😂',
                                                '🥹',
                                                '😭',
                                                '❤️',
                                                '👍',
                                                '👏',
                                                '🙏',
                                                '🔥',
                                                '🇧🇩',
                                                '🌙',
                                                '🌻',
                                                '💚',
                                                '🤝',
                                                '🎉',
                                                '✅',
                                                '📚'
                                              ])
                                                TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                            ctx, symbol),
                                                    child: Text(symbol,
                                                        style: const TextStyle(
                                                            fontSize: 26)))
                                            ])));
                                if (symbol != null &&
                                    mounted &&
                                    input.text.length + symbol.length <= 2000) {
                                  input.text += symbol;
                                  composing(input.text);
                                }
                              }),
                          Expanded(
                              child: TextField(
                                  controller: input,
                                  onChanged: composing,
                                  minLines: 1,
                                  maxLines: 4,
                                  maxLength: 2000,
                                  decoration: const InputDecoration(
                                      counterText: '',
                                      hintText: 'Message · বার্তা',
                                      border: OutlineInputBorder()))),
                          const SizedBox(width: 8),
                          IconButton.filled(
                              tooltip: 'Send',
                              onPressed: submit,
                              icon: const Icon(Icons.send))
                        ]))
                  ])))));
}
