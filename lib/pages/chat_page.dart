import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/chat/chat_service.dart';
import '../models/thread.dart';

class ChatPage extends StatefulWidget {
  final String name, peer;
  const ChatPage({super.key, required this.name, required this.peer});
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
  final failed = <String, ({String text, String? quote})>{};
  @override
  void dispose() {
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

  Future<void> send(String id, String text, String? quote) async {
    try {
      await chat.send(widget.peer, id, text, quote);
    } catch (_) {
      if (mounted) setState(() => failed[id] = (text: text, quote: quote));
    }
  }

  void submit() {
    final text = validatedText(input.text);
    if (text == null) return;
    send(chat.messages(widget.peer).doc().id, text, reply);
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
        case 'Reply':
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
                      title: const Text('Delete for both people?'),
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
              : Text(widget.name),
          actions: [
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
                                      ModalRoute.of(context)?.isCurrent ==
                                          true &&
                                      latest != null &&
                                      byId.containsKey(latest) &&
                                      info?['sender'] == widget.peer &&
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
                                                    limit += 40;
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
                                                : mine
                                                    ? 'Sent'
                                                    : '';
                                        return Align(
                                            alignment: mine
                                                ? Alignment.centerRight
                                                : Alignment.centerLeft,
                                            child: Container(
                                                constraints: BoxConstraints(
                                                    maxWidth: MediaQuery.sizeOf(
                                                                context)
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
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            18)),
                                                child:
                                                    Row(mainAxisSize: MainAxisSize.min, children: [
                                                  Flexible(
                                                      child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                        if (!deleted &&
                                                            data['reply'] !=
                                                                null)
                                                          Text(
                                                              quote == null
                                                                  ? '↪ Earlier message'
                                                                  : quote['deleted'] ==
                                                                          true
                                                                      ? '↪ Deleted'
                                                                      : '↪ ' +
                                                                          quote[
                                                                              'message'],
                                                              maxLines: 2,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: Theme.of(
                                                                      context)
                                                                  .textTheme
                                                                  .bodySmall),
                                                        Text(
                                                            deleted
                                                                ? 'Message deleted'
                                                                : data[
                                                                    'message'],
                                                            style:
                                                                const TextStyle(
                                                                    fontSize:
                                                                        16)),
                                                        if (!deleted &&
                                                            data['reactions'] !=
                                                                null)
                                                          Text(
                                                              (data['reactions']
                                                                      as Map)
                                                                  .values
                                                                  .join(' ')),
                                                        Text(
                                                            [
                                                              if (date != null)
                                                                MaterialLocalizations.of(
                                                                        context)
                                                                    .formatShortDate(
                                                                        date),
                                                              if (date != null)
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
                                                        itemBuilder: (_) => [
                                                              for (final v in [
                                                                'Reply',
                                                                'Copy',
                                                                '❤️',
                                                                '👍',
                                                                '😂',
                                                                if (mine) ...[
                                                                  'Edit',
                                                                  'Delete'
                                                                ]
                                                              ])
                                                                PopupMenuItem(
                                                                    value: v,
                                                                    child:
                                                                        Text(v))
                                                            ])
                                                ])));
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
                                send(id, item.text, item.quote);
                              },
                              child: const Text('Retry'))),
                    if (reply != null)
                      ListTile(
                          title: const Text('Replying to selected message'),
                          trailing: IconButton(
                              onPressed: () => setState(() => reply = null),
                              icon: const Icon(Icons.close))),
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          Expanded(
                              child: TextField(
                                  controller: input,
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
