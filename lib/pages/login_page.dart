import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth/auth_feedback.dart';
import 'package:flutter/foundation.dart';
import '../components/conversation_art.dart';
import 'practice.dart' if (dart.library.html) 'practice_web.dart';
import 'package:flutter/material.dart';
import '../services/auth/auth_service.dart';

class LoginPage extends StatefulWidget {
  final VoidCallback? onTap;
  final bool register;
  const LoginPage({super.key, required this.onTap, this.register = false});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(),
      pw = TextEditingController(),
      confirm = TextEditingController();
  bool busy = false;
  String notice = '';
  @override
  void dispose() {
    email.dispose();
    pw.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> submit({bool reset = false}) async {
    if (busy) return;
    if (!email.text.trim().contains('@')) {
      setState(() => notice = 'Enter your email address.');
      return;
    }
    if (widget.register && (pw.text != confirm.text || pw.text.length < 8)) {
      setState(
          () => notice = 'Use matching passwords of at least 8 characters.');
      return;
    }
    setState(() {
      busy = true;
      notice = '';
    });
    final auth = AuthService();
    try {
      if (reset) {
        await auth.reset(email.text);
        notice = resetFeedback;
      } else if (widget.register) {
        await auth.signUpWithEmailPassword(email.text, pw.text);
      } else {
        await auth.signInWithEmailPassword(email.text, pw.text);
      }
    } on FirebaseAuthException catch (error) {
      notice = authFeedback(error.code, reset: reset);
    } catch (_) {
      notice = authFeedback('unknown');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool visible = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final register = widget.register;
    final compact = MediaQuery.sizeOf(context).height < 670;
    final wide = MediaQuery.sizeOf(context).width >= 930;
    final form = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: AutofillGroup(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Row(children: [
                Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(15)),
                    child: Icon(Icons.forum_rounded,
                        color: colors.onPrimary, size: 27)),
                const SizedBox(width: 12),
                const Flexible(
                    child: Text('Kotha Barta',
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8)))
              ]),
              SizedBox(height: compact ? 10 : 28),
              Text(register ? 'Join Kotha Barta' : 'Welcome back',
                  style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.2)),
              const SizedBox(height: 6),
              Text(
                  register
                      ? 'Use a unique password with at least 8 characters.'
                      : 'স্বাগতম! Sign in to see your conversations.',
                  style:
                      TextStyle(color: colors.onSurfaceVariant, fontSize: 15)),
              SizedBox(height: compact ? 14 : 26),
              TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.alternate_email_rounded))),
              const SizedBox(height: 16),
              TextField(
                  controller: pw,
                  obscureText: !visible,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: [
                    register
                        ? AutofillHints.newPassword
                        : AutofillHints.password
                  ],
                  textInputAction:
                      register ? TextInputAction.next : TextInputAction.done,
                  onSubmitted: register ? null : (_) => submit(),
                  decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                          tooltip: visible ? 'Hide password' : 'Show password',
                          onPressed: () => setState(() => visible = !visible),
                          icon: Icon(visible
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined)))),
              if (register) ...[
                const SizedBox(height: 16),
                TextField(
                    controller: confirm,
                    obscureText: !visible,
                    autocorrect: false,
                    enableSuggestions: false,
                    onSubmitted: (_) => submit(),
                    decoration: const InputDecoration(
                        labelText: 'Confirm password',
                        prefixIcon: Icon(Icons.lock_outline_rounded))),
                SizedBox(height: compact ? 8 : 18)
              ] else
                Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                        onPressed: busy ? null : () => submit(reset: true),
                        child: const Text('Forgot password?'))),
              if (notice.isNotEmpty)
                Semantics(
                    liveRegion: true,
                    child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(notice,
                            style: TextStyle(
                                color: notice == resetFeedback
                                    ? colors.primary
                                    : colors.error)))),
              FilledButton(
                  onPressed: busy ? null : () => submit(),
                  child: Text(busy
                      ? 'Please wait…'
                      : register
                          ? 'Create account'
                          : 'Sign in')),
              const SizedBox(height: 5),
              TextButton(
                  onPressed: busy ? null : widget.onTap,
                  child:
                      Text(register ? 'Back to sign in' : 'Create an account')),
              if (kIsWeb && !register) ...[
                const Divider(height: 24),
                TextButton.icon(
                    onPressed: openPractice,
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text('Try a practice chat · Local only'))
              ]
            ])));
    return Scaffold(
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                        horizontal: wide ? 32 : 22, vertical: compact ? 8 : 22),
                    child: wide
                        ? ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1080),
                            child: Row(children: [
                              const Expanded(
                                  child: AspectRatio(
                                      aspectRatio: 0.8,
                                      child: ConversationArt())),
                              const SizedBox(width: 62),
                              Expanded(child: Center(child: form))
                            ]))
                        : form))));
  }
}
