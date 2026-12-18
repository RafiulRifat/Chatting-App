import 'package:flutter/material.dart';

class ConversationArt extends StatelessWidget {
  const ConversationArt({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: Container(
          decoration: BoxDecoration(
              color: const Color(0xff5034c6),
              borderRadius: BorderRadius.circular(34)),
          clipBehavior: Clip.antiAlias,
          child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                  width: 480,
                  height: 600,
                  child: Stack(children: [
                    const Positioned(
                        right: -130,
                        top: -160,
                        child: CircleAvatar(
                            radius: 214, backgroundColor: Color(0xff6348dc))),
                    const Positioned(
                        left: -95,
                        bottom: -155,
                        child: CircleAvatar(
                            radius: 242, backgroundColor: Color(0xff6145da))),
                    const Positioned(
                        left: 42,
                        top: 46,
                        child: Text('Good talks.\nCloser friends.',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 51,
                                height: 1.05,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -2))),
                    const Positioned(
                        left: 44,
                        top: 183,
                        child: Text('Chat in English or বাংলা',
                            style: TextStyle(
                                color: Color(0xffe0d7ff),
                                fontSize: 19,
                                fontWeight: FontWeight.w500))),
                    const Positioned(
                        top: 246,
                        right: 50,
                        child: Icon(Icons.auto_awesome_rounded,
                            size: 42, color: Color(0xffffdf85))),
                    Positioned(
                        left: 41,
                        top: 278,
                        child: Transform.rotate(
                            angle: -0.055,
                            child: const _Bubble(
                                'চা খাবে?', 'N', Color(0xffffce82), false))),
                    Positioned(
                        right: 42,
                        top: 378,
                        child: Transform.rotate(
                            angle: 0.05,
                            child: const _Bubble('See you at 5!', 'R',
                                Color(0xffb3f2d9), true))),
                    Positioned(
                        left: 80,
                        top: 479,
                        child: Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 17, horizontal: 24),
                            decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(30)),
                            child: Row(children: [
                              for (final c in const [
                                0xff523ac4,
                                0xff9382ea,
                                0xffc1b6f7
                              ])
                                Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: CircleAvatar(
                                        radius: 5, backgroundColor: Color(c)))
                            ]))),
                    const Positioned(
                        right: 104,
                        bottom: 29,
                        child: Icon(Icons.favorite_rounded,
                            size: 56, color: Color(0xffff99a6))),
                  ])))));
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message, this.initial, this.color, this.mine);
  final String message, initial;
  final Color color;
  final bool mine;
  @override
  Widget build(BuildContext context) => Row(
          textDirection: mine ? TextDirection.rtl : TextDirection.ltr,
          children: [
            CircleAvatar(
                radius: 29,
                backgroundColor: color,
                child: Text(initial,
                    style: const TextStyle(
                        color: Color(0xff25203c),
                        fontSize: 25,
                        fontWeight: FontWeight.bold))),
            const SizedBox(width: 12),
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 19),
                decoration: BoxDecoration(
                    color: mine ? color : Colors.white,
                    borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(26),
                        topRight: const Radius.circular(26),
                        bottomLeft: Radius.circular(mine ? 26 : 4),
                        bottomRight: Radius.circular(mine ? 4 : 26))),
                child: Row(children: [
                  Text(message,
                      style: const TextStyle(
                          fontSize: 24,
                          color: Color(0xff211e39),
                          fontWeight: FontWeight.w600)),
                  if (mine)
                    const Padding(
                        padding: EdgeInsets.only(left: 10),
                        child: Icon(Icons.done_all_rounded,
                            color: Color(0xff18664d)))
                ]))
          ]);
}
