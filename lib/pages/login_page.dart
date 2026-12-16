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
        notice = 'If registered, check your email for a reset link.';
      } else if (widget.register) {
        await auth.signUpWithEmailPassword(email.text, pw.text);
      } else {
        await auth.signInWithEmailPassword(email.text, pw.text);
      }
    } catch (_) {
      notice = 'Request failed. Check your details and connection.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      body: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                                alignment: Alignment.centerLeft,
                                child: Icon(Icons.forum_rounded,
                                    size: 48,
                                    color:
                                        Theme.of(context).colorScheme.primary)),
                            const SizedBox(height: 18),
                            Text('Kotha Barta',
                                style:
                                    Theme.of(context).textTheme.headlineLarge),
                            Text(widget.register
                                ? 'Create an account'
                                : 'স্বাগতম · Welcome back'),
                            const SizedBox(height: 24),
                            TextField(
                                controller: email,
                                keyboardType: TextInputType.emailAddress,
                                autocorrect: false,
                                decoration:
                                    const InputDecoration(labelText: 'Email')),
                            TextField(
                                controller: pw,
                                obscureText: true,
                                decoration: const InputDecoration(
                                    labelText: 'Password')),
                            if (widget.register)
                              TextField(
                                  controller: confirm,
                                  obscureText: true,
                                  decoration: const InputDecoration(
                                      labelText: 'Confirm password')),
                            if (!widget.register)
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                      onPressed: busy
                                          ? null
                                          : () => submit(reset: true),
                                      child: const Text('Forgot password?'))),
                            if (notice.isNotEmpty) Text(notice),
                            const SizedBox(height: 16),
                            FilledButton(
                                onPressed: busy ? null : () => submit(),
                                child: Text(busy
                                    ? 'Please wait…'
                                    : widget.register
                                        ? 'Create account'
                                        : 'Sign in')),
                            TextButton(
                                onPressed: busy ? null : widget.onTap,
                                child: Text(widget.register
                                    ? 'Back to sign in'
                                    : 'Create an account'))
                          ]))))));
}
