import 'package:flutter/material.dart';
import 'ui/widgets.dart';

class LoginView extends StatefulWidget {
  const LoginView({super.key, required this.onSubmit, this.notice});

  /// Returns an error message, or null on success.
  final Future<String?> Function(String user, String pass) onSubmit;

  /// Shown in a red card (e.g. "you were logged out because...").
  final String? notice;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _user = TextEditingController(text: 'demo');
  final _pass = TextEditingController(text: 'demo123');
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final err = await widget.onSubmit(_user.text.trim(), _pass.text);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = err;
    });
  }

  InputDecoration _dec(String label, IconData icon, {Widget? suffix}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: kGrey),
      prefixIcon: Icon(icon, color: kGrey),
      suffixIcon: suffix,
      filled: true,
      fillColor: kGlass,
      border: border(kGlassBorder),
      enabledBorder: border(kGlassBorder),
      focusedBorder: border(kViolet, 1.5),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(colors: [kViolet, kCyan]),
                  ),
                  child: const Icon(
                    Icons.verified_user_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'TokenFlow',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Sign in to your demo account',
                textAlign: TextAlign.center,
                style: TextStyle(color: kGrey, fontSize: 14),
              ),
              const SizedBox(height: 28),
              if (widget.notice != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: kRed.withAlpha(30),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kRed.withAlpha(120)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: kRed),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.notice!,
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _user,
                style: const TextStyle(color: Colors.white),
                textInputAction: TextInputAction.next,
                decoration: _dec('Username', Icons.person_rounded),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pass,
                obscureText: _obscure,
                style: const TextStyle(color: Colors.white),
                onSubmitted: (_) => _loading ? null : _submit(),
                decoration: _dec(
                  'Password',
                  Icons.lock_rounded,
                  suffix: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      color: kGrey,
                    ),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: kRed, fontSize: 13),
                ),
              ],
              const SizedBox(height: 20),
              GradientButton(
                label: 'Sign in',
                icon: Icons.login_rounded,
                loading: _loading,
                onTap: _submit,
              ),
              const SizedBox(height: 16),
              const Text(
                'Demo credentials: demo / demo123',
                textAlign: TextAlign.center,
                style: TextStyle(color: kGrey, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
