import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../services/chat/chat_service.dart';
import 'tools.dart';

bool _busy = false;
StreamSubscription<DocumentSnapshot<Data>> listenCalls(
    BuildContext context, ChatService chat) {
  String? last;
  return chat.db.collection('calls').doc(chat.me).snapshots().listen(
      (snap) async {
    final d = snap.data();
    if (!context.mounted ||
        _busy ||
        d == null ||
        d['state'] != 'ringing' ||
        last == d['key'] ||
        snap.metadata.isFromCache) return;
    final at = d['at'] as Timestamp?;
    if (at == null || DateTime.now().difference(at.toDate()).inSeconds >= 60) {
      return;
    }
    last = d['key'];
    _busy = true;
    try {
      final who = await chat.profiles.doc(d['from']).get();
      if (!context.mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => CallScreen(chat, d['from'],
              who.data()?['name'] ?? 'Unknown caller', d['video'], d)));
    } catch (_) {
      if (context.mounted) toast(context, 'Call unavailable');
    } finally {
      _busy = false;
    }
  }, onError: (Object _) {});
}

Future<void> dial(BuildContext c, ChatService chat, String peer, String name,
    bool video) async {
  if (_busy) return;
  if (!await confirm(c,
      'Start a ${video ? "video" : "voice"} call with $name? Direct calls share network addresses with the other person. Both users must have the app open.')) {
    return;
  }
  if (!c.mounted || _busy) return;
  _busy = true;
  try {
    await Navigator.push(
        c,
        MaterialPageRoute(
            builder: (_) => CallScreen(chat, peer, name, video, null)));
  } finally {
    _busy = false;
  }
}

class CallScreen extends StatefulWidget {
  final ChatService chat;
  final String peer, name;
  final bool video;
  final Data? incoming;
  const CallScreen(this.chat, this.peer, this.name, this.video, this.incoming,
      {super.key});
  @override
  State<CallScreen> createState() => _Call();
}

class _Call extends State<CallScreen> {
  final local = RTCVideoRenderer(), remote = RTCVideoRenderer();
  MediaStream? stream;
  RTCPeerConnection? pc;
  late final ref = widget.chat.db
      .collection('calls')
      .doc(widget.incoming == null ? widget.peer : widget.chat.me);
  late final key = widget.incoming?['key'] ?? widget.chat.rooms.doc().id;
  StreamSubscription<DocumentSnapshot<Data>>? sub;
  Timer? timeout, disconnect;
  String status = 'Connecting…';
  bool accepted = false,
      answered = false,
      ready = false,
      mute = false,
      camera = true,
      ending = false,
      connected = false,
      published = false;
  @override
  void initState() {
    super.initState();
    timeout = Timer(const Duration(seconds: 60), () {
      if (!connected) end();
    });
    if (widget.incoming == null) {
      start();
    } else {
      published = true;
      watch();
    }
  }

  void watch() {
    sub = ref.snapshots().listen((s) async {
      if (!mounted || ending || s.metadata.isFromCache) return;
      final d = s.data();
      if (d == null || d['key'] != key || d['state'] == 'ended') {
        end();
        return;
      }
      if (widget.incoming == null && d['state'] == 'accepted' && !answered) {
        answered = true;
        try {
          await pc!.setRemoteDescription(
              RTCSessionDescription(d['answer'], 'answer'));
        } catch (_) {
          end();
        }
      }
    }, onError: (Object _) => end());
  }

  Future<void> start() async {
    setState(() => accepted = true);
    try {
      await local.initialize();
      await remote.initialize();
      if (!mounted || ending) return;
      ready = true;
      final media = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': widget.video ? {'facingMode': 'user'} : false
      });
      if (!mounted || ending) {
        for (final t in media.getTracks()) {
          await t.stop();
        }
        await media.dispose();
        return;
      }
      stream = media;
      local.srcObject = media;
      final p = await createPeerConnection({
        'iceServers': [
          {'urls': 'stun:stun.l.google.com:19302'}
        ],
        'sdpSemantics': 'unified-plan'
      });
      if (!mounted || ending) {
        await p.close();
        return;
      }
      pc = p;
      p.onTrack = (e) {
        if (mounted && !ending && e.streams.isNotEmpty) {
          setState(() => remote.srcObject = e.streams.first);
        }
      };
      p.onConnectionState = (s) {
        if (!mounted || ending) return;
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          disconnect?.cancel();
          timeout?.cancel();
          setState(() {
            connected = true;
            status = 'Connected';
          });
        }
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          disconnect?.cancel();
          disconnect = Timer(const Duration(seconds: 15), end);
          setState(() => status = 'Reconnecting…');
        }
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            s == RTCPeerConnectionState.RTCPeerConnectionStateClosed) end();
      };
      for (final t in media.getTracks()) {
        await p.addTrack(t, media);
      }
      final gathering = Completer<void>();
      p.onIceGatheringState = (s) {
        if (s == RTCIceGatheringState.RTCIceGatheringStateComplete &&
            !gathering.isCompleted) gathering.complete();
      };
      if (widget.incoming != null) {
        await p.setRemoteDescription(
            RTCSessionDescription(widget.incoming!['offer'], 'offer'));
      }
      await p.setLocalDescription(widget.incoming == null
          ? await p.createOffer()
          : await p.createAnswer());
      await gathering.future
          .timeout(const Duration(seconds: 6), onTimeout: () {});
      final sdp = (await p.getLocalDescription())!.sdp!;
      if (!mounted || ending) return;
      if (widget.incoming == null) {
        await ref.set({
          'key': key,
          'from': widget.chat.me,
          'video': widget.video,
          'offer': sdp,
          'state': 'ringing',
          'at': FieldValue.serverTimestamp()
        });
        published = true;
        if (!mounted || ending) {
          await closeSignal();
          return;
        }
        watch();
        setState(() => status = 'Ringing…');
      } else {
        await ref.update({'key': key, 'answer': sdp, 'state': 'accepted'});
      }
    } catch (_) {
      if (mounted && !ending) {
        toast(context,
            'Call unavailable. Check permissions, connection and whether the contact is busy.');
        end();
      }
    }
  }

  Future<void> closeSignal() async {
    if (!published) return;
    try {
      await ref.update({
        'key': key,
        'state': 'ended',
        'offer': FieldValue.delete(),
        'answer': FieldValue.delete()
      });
    } catch (_) {}
  }

  void end() {
    if (ending) return;
    ending = true;
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    ending = true;
    timeout?.cancel();
    disconnect?.cancel();
    sub?.cancel();
    closeSignal();
    for (final t in stream?.getTracks() ?? <MediaStreamTrack>[]) {
      t.stop();
    }
    stream?.dispose();
    pc?.close();
    local.dispose();
    remote.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      backgroundColor: const Color(0xff102432),
      body: SafeArea(
          child: Column(children: [
        const SizedBox(height: 32),
        Text(widget.name,
            style: const TextStyle(color: Colors.white, fontSize: 24)),
        Text(
            accepted
                ? status
                : 'Incoming ${widget.video ? "video" : "voice"} call',
            style: const TextStyle(color: Colors.white70)),
        Expanded(
            child: Stack(alignment: Alignment.center, children: [
          if (ready) Positioned.fill(child: RTCVideoView(remote)),
          if (!connected || !widget.video)
            const Icon(Icons.account_circle, size: 100, color: Colors.white54),
          if (widget.video && ready && camera)
            Positioned(
                right: 20,
                bottom: 10,
                width: 108,
                height: 145,
                child: RTCVideoView(local, mirror: true)),
        ])),
        if (!accepted)
          const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                  'Accepting shares your network address with the caller.',
                  style: TextStyle(color: Colors.white70))),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          if (!accepted)
            IconButton.filled(
                tooltip: 'Accept',
                onPressed: start,
                icon: const Icon(Icons.call)),
          if (accepted && stream != null)
            IconButton.filled(
                tooltip: 'Microphone',
                onPressed: () => setState(() {
                      mute = !mute;
                      for (final t in stream!.getAudioTracks()) {
                        t.enabled = !mute;
                      }
                    }),
                icon: Icon(mute ? Icons.mic_off : Icons.mic)),
          IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: Colors.red),
              tooltip: 'End call',
              onPressed: end,
              icon: const Icon(Icons.call_end)),
          if (accepted && widget.video && stream != null)
            IconButton.filled(
                tooltip: 'Camera',
                onPressed: () => setState(() {
                      camera = !camera;
                      for (final t in stream!.getVideoTracks()) {
                        t.enabled = camera;
                      }
                    }),
                icon: Icon(camera ? Icons.videocam : Icons.videocam_off))
        ]),
        const SizedBox(height: 36)
      ])));
}
