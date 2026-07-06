import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main.dart' show C, supabase;
import 'auth_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _servers = ['Kelerog', 'Tiliwan', 'Talok', 'Blair'];

  String? _username;
  String? _server;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });

    final userId = supabase.auth.currentUser?.id;
    debugPrint('[Profile] userId=$userId');

    if (userId == null) {
      if (mounted) setState(() { _loading = false; _error = 'Non connecté (userId null)'; });
      return;
    }

    try {
      // Select only columns we know exist; server may be missing if migration didn't run
      final res = await supabase
          .from('profiles')
          .select('*')          // grab everything so we can see what's there
          .eq('id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));

      debugPrint('[Profile] raw response: $res');

      if (!mounted) return;

      if (res == null) {
        setState(() {
          _loading = false;
          _error = 'Profil introuvable — la ligne profiles est manquante pour cet utilisateur.';
        });
        return;
      }

      setState(() {
        _username = res['username'] as String?;
        // server column may not exist yet if migration hasn't run
        _server   = res['server']   as String? ?? 'Kelerog';
        _loading  = false;
      });
    } catch (e, st) {
      debugPrint('[Profile] error: $e\n$st');
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    }
  }

  Future<void> _changeServer(String newServer) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.parchmentDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Changer de serveur',
            style: GoogleFonts.cinzel(
                color: C.textPrimary, fontWeight: FontWeight.w700)),
        content: Text(
          'Tu passeras sur $newServer.\nDans l\'onglet Échanges tu ne verras plus que les joueurs de ce serveur.',
          style: GoogleFonts.lato(color: C.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Annuler', style: GoogleFonts.lato(color: C.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      await supabase
          .from('profiles')
          .update({'server': newServer})
          .eq('id', userId);
      if (mounted) setState(() { _server = newServer; _saving = false; });
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: C.danger),
        );
      }
    }
  }

  Future<void> _signOut() async {
    await supabase.auth.signOut();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthScreen()),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = supabase.auth.currentUser?.email ?? '';

    return Scaffold(
      backgroundColor: C.parchment,
      appBar: AppBar(
        title: Text('Profil',
            style: GoogleFonts.cinzelDecorative(
                color: C.goldLight, fontSize: 17, fontWeight: FontWeight.w700)),
        backgroundColor: C.darkBg,
        // Refresh button so you can retry without restarting the app
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: C.goldLight),
            onPressed: _loadProfile,
          ),
        ],
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: C.gold),
                  const SizedBox(height: 16),
                  Text('Chargement du profil…',
                      style: GoogleFonts.lato(color: C.textSecondary, fontSize: 13)),
                  const SizedBox(height: 24),
                  // Emergency sign-out even while loading
                  TextButton.icon(
                    icon: const Icon(Icons.logout, size: 14, color: C.danger),
                    label: Text('Se déconnecter quand même',
                        style: GoogleFonts.lato(color: C.danger, fontSize: 12)),
                    onPressed: _signOut,
                  ),
                ],
              ),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, color: C.danger, size: 48),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.lato(color: C.textSecondary, fontSize: 13),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                            onPressed: _loadProfile,
                            child: const Text('Réessayer')),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.logout, size: 14),
                          label: const Text('Se déconnecter'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: C.danger,
                            side: const BorderSide(color: C.danger),
                          ),
                          onPressed: _signOut,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [

                    // ── Identity card ───────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: C.parchmentDark,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: C.parchmentBorder),
                      ),
                      child: Row(children: [
                        Container(
                          width: 56, height: 56,
                          decoration: BoxDecoration(
                            color: C.darkCard, shape: BoxShape.circle,
                            border: Border.all(color: C.goldDark, width: 2),
                          ),
                          child: const Icon(Icons.person, color: C.gold, size: 30),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_username ?? '—',
                                  style: GoogleFonts.cinzel(
                                      color: C.textPrimary, fontSize: 16,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text(email,
                                  style: GoogleFonts.lato(
                                      color: C.textSecondary, fontSize: 12)),
                            ],
                          ),
                        ),
                      ]),
                    ),

                    const SizedBox(height: 20),

                    // ── Server card ─────────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: C.parchmentDark,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: C.parchmentBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.dns_outlined,
                                size: 18, color: C.textSecondary),
                            const SizedBox(width: 8),
                            Text('Serveur',
                                style: GoogleFonts.lato(
                                    color: C.textSecondary, fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.5)),
                          ]),
                          const SizedBox(height: 12),

                          // Current server chip
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: C.gold.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: C.gold.withOpacity(0.4)),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.public, size: 16, color: C.gold),
                              const SizedBox(width: 6),
                              Text(_server ?? '—',
                                  style: GoogleFonts.cinzel(
                                      color: C.goldDark,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15)),
                            ]),
                          ),

                          const SizedBox(height: 18),
                          Text('Changer de serveur',
                              style: GoogleFonts.lato(
                                  color: C.textSecondary, fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 10),

                          if (_saving)
                            const Center(child: CircularProgressIndicator(color: C.gold))
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _servers.map((s) {
                                final active = s == _server;
                                return GestureDetector(
                                  onTap: active ? null : () => _changeServer(s),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 9),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? C.gold
                                          : C.parchmentBorder.withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: active ? C.goldDark : C.parchmentBorder,
                                      ),
                                    ),
                                    child: Text(s,
                                        style: GoogleFonts.lato(
                                            color: active ? C.textPrimary : C.textSecondary,
                                            fontWeight: active
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            fontSize: 13)),
                                  ),
                                );
                              }).toList(),
                            ),

                          const SizedBox(height: 12),
                          Text(
                            'Les échanges ne montrent que les joueurs du même serveur.',
                            style: GoogleFonts.lato(
                                color: C.textSecondary, fontSize: 11,
                                fontStyle: FontStyle.italic),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // ── Sign out ────────────────────────────────────────────
                    OutlinedButton.icon(
                      icon: const Icon(Icons.logout, size: 16),
                      label: const Text('Se déconnecter'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: C.danger,
                        side: const BorderSide(color: C.danger),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _signOut,
                    ),
                  ],
                ),
    );
  }
}