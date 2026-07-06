import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart' show C, supabase;
import 'main_shell.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _emailCtrl    = TextEditingController();
  final _passCtrl     = TextEditingController();
  final _usernameCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  static const _servers = ['Kelerog', 'Tiliwan', 'Talok', 'Blair'];
  String _selectedServer = 'Kelerog';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  void _goToMain() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainShell()),
    );
  }

  Future<void> _signIn() async {
    setState(() { _loading = true; _error = null; });
    try {
      await supabase.auth.signInWithPassword(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
      if (mounted) _goToMain();
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signUp() async {
    final username = _usernameCtrl.text.trim();
    final email    = _emailCtrl.text.trim();
    final password = _passCtrl.text;

    if (username.isEmpty)    { setState(() => _error = 'Pseudo requis'); return; }
    if (email.isEmpty)       { setState(() => _error = 'Email requis');  return; }
    if (password.length < 6) { setState(() => _error = 'Mot de passe trop court (6 min)'); return; }

    setState(() { _loading = true; _error = null; });

    try {
      // Create the auth user — no email confirmation needed
      final res = await supabase.auth.signUp(
        email: email,
        password: password,
         data: {
    'username': username,
    'server': _selectedServer,   // ← add this
  },
);

      if (!mounted) return;



      // Always proceed to the app — no email verification gate
      // (disable email confirmation in Supabase Dashboard → Auth → Settings)
      if (mounted) {
        if (res.session != null) {
          // Session already active (email confirmation OFF) → go directly
          _goToMain();
        } else {
          // Session is null means Supabase still requires confirmation.
          // Sign in manually to bypass it.
          try {
            await supabase.auth.signInWithPassword(
              email: email,
              password: password,
            );
            if (mounted) _goToMain();
          } on AuthException catch (_) {
            // Supabase requires email confirmation and won't let us bypass it
            // from the client — show a friendly message instead of an error
            setState(() => _error =
                'Vérifie tes emails pour confirmer ton compte, puis connecte-toi.');
            _tabs.animateTo(0);
            _passCtrl.clear();
          }
        }
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.darkBg,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 48),
            const Icon(Icons.grass, color: C.gold, size: 48),
            const SizedBox(height: 12),
            Text('Moisson Touch',
                style: GoogleFonts.cinzelDecorative(
                    color: C.goldLight, fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Traqueur d\'Ocre — Dofus Touch',
                style: GoogleFonts.lato(color: C.textSecondary, fontSize: 13)),
            const SizedBox(height: 40),

            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  color: C.parchment,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border.all(color: C.parchmentBorder, width: 1),
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(23)),
                  child: Column(
                    children: [
                      Container(height: 2, color: C.goldDark),

                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                        decoration: BoxDecoration(
                          color: C.parchmentDark,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: C.parchmentBorder),
                        ),
                        child: TabBar(
                          controller: _tabs,
                          tabs: const [Tab(text: 'Connexion'), Tab(text: 'Inscription')],
                          indicator: BoxDecoration(
                              color: C.gold, borderRadius: BorderRadius.circular(8)),
                          labelColor: C.textPrimary,
                          unselectedLabelColor: C.textSecondary,
                          dividerColor: Colors.transparent,
                          splashBorderRadius: BorderRadius.circular(8),
                        ),
                      ),

                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: C.danger.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: C.danger.withOpacity(0.4)),
                            ),
                            child: Text(_error!,
                                style: GoogleFonts.lato(
                                    color: C.danger, fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),

                      Expanded(
                        child: TabBarView(
                          controller: _tabs,
                          children: [
                            // ── Login tab ──────────────────────────────────
                            _FormPadding(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: 8),
                                  _field(_emailCtrl, 'Email', Icons.email_outlined,
                                      type: TextInputType.emailAddress),
                                  const SizedBox(height: 14),
                                  _field(_passCtrl, 'Mot de passe', Icons.lock_outline,
                                      obscure: true),
                                  const SizedBox(height: 24),
                                  _SubmitButton(
                                      label: 'Se connecter',
                                      loading: _loading,
                                      onPressed: _signIn),
                                ],
                              ),
                            ),

                            // ── Register tab ───────────────────────────────
                            _FormPadding(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: 8),
                                  _field(_usernameCtrl, 'Pseudo en jeu',
                                      Icons.person_outline),
                                  const SizedBox(height: 14),
                                  _field(_emailCtrl, 'Email', Icons.email_outlined,
                                      type: TextInputType.emailAddress),
                                  const SizedBox(height: 14),
                                  _field(_passCtrl, 'Mot de passe', Icons.lock_outline,
                                      obscure: true),
                                  const SizedBox(height: 14),

                                  // ── Server picker ──────────────────────
                                  DropdownButtonFormField<String>(
                                    value: _selectedServer,
                                    decoration: InputDecoration(
                                      labelText: 'Serveur',
                                      prefixIcon: const Icon(Icons.dns_outlined,
                                          size: 18, color: C.textSecondary),
                                    ),
                                    dropdownColor: C.parchmentDark,
                                    style: GoogleFonts.lato(
                                        color: C.textPrimary, fontSize: 14),
                                    items: _servers
                                        .map((s) => DropdownMenuItem(
                                              value: s,
                                              child: Text(s),
                                            ))
                                        .toList(),
                                    onChanged: (v) {
                                      if (v != null) setState(() => _selectedServer = v);
                                    },
                                  ),

                                  const SizedBox(height: 24),
                                  _SubmitButton(
                                      label: 'Créer mon compte',
                                      loading: _loading,
                                      onPressed: _signUp),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController ctrl, String label, IconData icon,
      {bool obscure = false, TextInputType? type}) {
    return TextField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: type,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 18, color: C.textSecondary),
      ),
    );
  }
}

class _FormPadding extends StatelessWidget {
  final Widget child;
  const _FormPadding({required this.child});
  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(padding: const EdgeInsets.all(24), child: child);
}

class _SubmitButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback onPressed;
  const _SubmitButton(
      {required this.label, required this.loading, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? const SizedBox(
              height: 18, width: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: C.textPrimary))
          : Text(label),
    );
  }
}