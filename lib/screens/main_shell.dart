import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main.dart' show C, supabase;
import 'auth_screen.dart';
import 'collection_screen.dart';
import 'echange_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  int _collectionEpoch = 0;
  final _echangesKey = GlobalKey<EchangesScreenState>();

  void refreshCollection() {
    setState(() => _collectionEpoch++);
  }

  @override
  void initState() {
    super.initState();
    _pingLastSeen();
  }

  Future<void> _pingLastSeen() async {
    try {
      final uid = supabase.auth.currentUser?.id;
      if (uid == null) return;
      await supabase
          .from('profiles')
          .update({'last_seen': DateTime.now().toUtc().toIso8601String()})
          .eq('id', uid);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      CollectionScreen(key: ValueKey(_collectionEpoch)),
      EchangesScreen(
        key: _echangesKey,
        onTradeAccepted: refreshCollection,
      ),
      const ProfileScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      backgroundColor: C.parchment,
      body: IndexedStack(index: _index, children: screens),
      bottomNavigationBar: _BottomNav(
        current: _index,
        onTap: (i) {
          setState(() => _index = i);
          if (i == 1) _echangesKey.currentState?.reload();
        },
      ),
    );
  }
}

// rest of _BottomNav and _NavItem unchanged...
// ── Bottom nav (unchanged) ─────────────────────────────────────────────────────
class _BottomNav extends StatelessWidget {
  final int current;
  final ValueChanged<int> onTap;
  const _BottomNav({required this.current, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: C.darkBg,
        border: Border(top: BorderSide(color: C.goldDark, width: 1.5)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavItem(icon: Icons.grass,            label: 'Collection', index: 0, current: current, onTap: onTap),
              _NavItem(icon: Icons.swap_horiz,        label: 'Échanges',   index: 1, current: current, onTap: onTap),
              _NavItem(icon: Icons.person_outline,    label: 'Profil',     index: 2, current: current, onTap: onTap),
              _NavItem(icon: Icons.settings_outlined, label: 'Réglages',   index: 3, current: current, onTap: onTap),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final int index;
  final int current;
  final ValueChanged<int> onTap;
  const _NavItem({required this.icon, required this.label,
      required this.index, required this.current, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final active = index == current;
    final color  = active ? C.gold : C.textSecondary;
    return GestureDetector(
      onTap: () => onTap(index),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 72,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 3),
          Text(label,
              style: GoogleFonts.lato(
                  color: color, fontSize: 10,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
          const SizedBox(height: 2),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: active ? 16 : 0, height: 2,
            decoration: BoxDecoration(
                color: C.gold, borderRadius: BorderRadius.circular(2)),
          ),
        ]),
      ),
    );
  }
}