import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main.dart' show C, supabase;
import 'package:moisson_touch/modals/trade_models.dart';
import 'trade_detail_screen.dart';
import 'trade_inbox_screen.dart';

class EchangesScreen extends StatefulWidget {
  final VoidCallback? onTradeAccepted;
  const EchangesScreen({super.key, this.onTradeAccepted});

  @override
  State<EchangesScreen> createState() => EchangesScreenState(); // ← no underscore
}

// ← no underscore on the class name
class EchangesScreenState extends State<EchangesScreen> {
  List<TradeBoardEntry> _entries = [];
  bool _loading = true;
  String? _error;
  int _pendingCount = 0;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _pingLastSeen();
    _load();
    _loadPendingCount();
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) { // ← 20s
      _pingLastSeen();
      _load();
      _loadPendingCount();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  // ← public method called by MainShell on tab tap
  void reload() {
    _pingLastSeen();
    _load();
    _loadPendingCount();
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

  Future<void> _load() async {
    try {
      final rows = await supabase
          .from('trade_matches')
          .select()
          .order('can_give_count', ascending: false);

      if (!mounted) return;
      setState(() {
        _entries = (rows as List)
            .map((r) => TradeBoardEntry.fromRow(r as Map<String, dynamic>))
            .where((e) => e.total > 0)
            .toList();
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _loadPendingCount() async {
    try {
      final uid = supabase.auth.currentUser?.id;
      if (uid == null) return;
      final rows = await supabase
          .from('trade_requests')
          .select('id')
          .eq('to_user_id', uid)
          .eq('status', 'pending');
      if (mounted) setState(() => _pendingCount = (rows as List).length);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.darkBg,
      appBar: AppBar(
        title: const Text('Échanges'),
        backgroundColor: C.darkBg,
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.inbox_rounded, color: C.goldLight),
                tooltip: 'Mes demandes reçues',
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => TradeInboxScreen(
                        onTradeAccepted: () {
                          widget.onTradeAccepted?.call(); // refresh collection
                          _load();                         // refresh trade board
                          _loadPendingCount();             // clear badge
                        },
                      ),
                    ),
                  );
                  _loadPendingCount();
                },
              ),
              if (_pendingCount > 0)
                Positioned(
                  top: 8, right: 8,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                        color: C.danger, shape: BoxShape.circle),
                    child: Text('$_pendingCount',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : _error != null
              ? _ErrorState(error: _error!, onRetry: _load)
              : _entries.isEmpty
                  ? _EmptyState()
                  : RefreshIndicator(
                      color: C.gold,
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _entries.length,
                        itemBuilder: (ctx, i) => _TradeCard(
                          entry: _entries[i],
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => TradeDetailScreen(entry: _entries[i]),
                            ),
                          ).then((_) => _load()),
                        ),
                      ),
                    ),
    );
  }
}

// ── Trade user card ────────────────────────────────────────────────────────────
class _TradeCard extends StatelessWidget {
  final TradeBoardEntry entry;
  final VoidCallback onTap;

  const _TradeCard({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final total = (entry.canGive + entry.canReceive).clamp(1, 999);
    final giveFraction = total == 0 ? 0.0 : entry.canGive / total;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1625),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF2D2840), width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row
              Row(
                children: [
                  // Avatar
                  Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2D2840),
                      shape: BoxShape.circle,
                      border: Border.all(color: C.gold.withOpacity(0.3), width: 1.5),
                    ),
                    child: const Icon(Icons.person, color: C.gold, size: 22),
                  ),
                  const SizedBox(width: 12),
                  // Name + last seen
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.username,
                            style: GoogleFonts.cinzel(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 15)),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(Icons.access_time, size: 12,
                                color: Color(0xFF8B7FBB)),
                            const SizedBox(width: 4),
                            Text(formatRelativeFr(entry.lastSeen),
                                style: const TextStyle(
                                    color: Color(0xFF8B7FBB), fontSize: 11)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // "X quête(s)" chip
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6C4FBF),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.swap_horiz, size: 13, color: Colors.white),
                        const SizedBox(width: 4),
                        Text('${entry.total} échange${entry.total > 1 ? 's' : ''}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Give/receive bar
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 26,
                  child: Row(
                    children: [
                      // Green: can give
                      if (entry.canGive > 0)
                        Flexible(
                          flex: entry.canGive,
                          child: Container(
                            color: const Color(0xFF2E7D32),
                            alignment: Alignment.center,
                            child: Text('${entry.canGive}',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ),
                      // Dark gap
                      if (entry.canGive > 0 && entry.canReceive > 0)
                        const SizedBox(width: 2),
                      // Red: can receive
                      if (entry.canReceive > 0)
                        Flexible(
                          flex: entry.canReceive,
                          child: Container(
                            color: const Color(0xFF7B1010),
                            alignment: Alignment.center,
                            child: Text('${entry.canReceive}',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // Legend
              Row(
                children: [
                  _Legend(color: const Color(0xFF2E7D32), label: 'Vous pouvez donner'),
                  const Spacer(),
                  _Legend(color: const Color(0xFF7B1010), label: 'Vous pouvez recevoir',
                      iconDown: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  final bool iconDown;
  const _Legend({required this.color, required this.label, this.iconDown = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(iconDown ? Icons.download_rounded : Icons.upload_rounded,
            size: 13, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: color, fontSize: 11,
            fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.people_outline, color: C.textSecondary, size: 56),
          const SizedBox(height: 16),
          Text('Aucun échange disponible',
              style: GoogleFonts.cinzel(color: C.textSecondary, fontSize: 15)),
          const SizedBox(height: 8),
          Text('Marque des monstres comme surplus\npour apparaître ici.',
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(color: C.textSecondary, fontSize: 13)),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorState({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: C.danger, size: 48),
          const SizedBox(height: 12),
          Text(error,
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(color: C.textSecondary, fontSize: 13)),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: onRetry, child: const Text('Réessayer')),
        ],
      ),
    );
  }
}