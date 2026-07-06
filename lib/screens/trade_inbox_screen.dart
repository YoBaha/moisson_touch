import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main.dart' show C, supabase;
import 'package:moisson_touch/modals/trade_models.dart';

class TradeInboxScreen extends StatefulWidget {
  final VoidCallback? onTradeAccepted;  // ← add this
  const TradeInboxScreen({super.key, this.onTradeAccepted});

  @override
  State<TradeInboxScreen> createState() => _TradeInboxScreenState();
}

class _TradeInboxScreenState extends State<TradeInboxScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<_RichTrade> _incoming = [];
  List<_RichTrade> _outgoing = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

Future<void> _load() async {
  setState(() => _loading = true);
  try {
    await MonsterCatalog.instance.ensureLoaded();
    final uid = supabase.auth.currentUser!.id;

    // Step 1: fetch trades
    final rows = await supabase
        .from('trade_requests')
        .select()
        .or('from_user_id.eq.$uid,to_user_id.eq.$uid')
        .order('created_at', ascending: false);

    if (!mounted) return;
    final tradeList = rows as List;
    if (tradeList.isEmpty) {
      setState(() { _incoming = []; _outgoing = []; _loading = false; });
      return;
    }

    // Step 2: collect all unique user IDs we need names for
    final userIds = <String>{};
    for (final r in tradeList) {
      userIds.add(r['from_user_id'] as String);
      userIds.add(r['to_user_id'] as String);
    }

    // Step 3: fetch those profiles in one query
    final profileRows = await supabase
        .from('profiles')
        .select('id, username')
        .inFilter('id', userIds.toList());

    final nameMap = <String, String>{
      for (final p in profileRows as List)
        p['id'] as String: (p['username'] as String? ?? 'Joueur')
    };

    // Step 4: assemble
    final all = tradeList.map((r) {
      final map = r as Map<String, dynamic>;
      map['from_username'] = nameMap[map['from_user_id']] ?? 'Joueur';
      map['to_username']   = nameMap[map['to_user_id']]   ?? 'Joueur';
      return _RichTrade.fromRow(map, uid);
    }).toList();

    setState(() {
      _incoming = all.where((t) => t.isIncoming).toList();
      _outgoing = all.where((t) => !t.isIncoming).toList();
      _loading  = false;
    });
  } catch (e) {
    debugPrint('Inbox load error: $e');
    if (mounted) setState(() => _loading = false);
  }
}

Future<void> _accept(String tradeId) async {
  try {
    await supabase.rpc('accept_trade_request', params: {'p_trade_id': tradeId});
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Échange accepté !'), backgroundColor: C.success));
      widget.onTradeAccepted?.call();  // ← triggers collection + board refresh
      _load();
    }
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e'), backgroundColor: C.danger));
    }
  }
}

// In trade_inbox_screen.dart, replace _decline():
Future<void> _decline(String tradeId) async {
  try {
    await supabase
        .from('trade_requests')
        .update({
          'status': 'declined',
          'responded_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', tradeId)
        .eq('status', 'pending')   // ← add this, matches the RLS using clause
        .eq('to_user_id', supabase.auth.currentUser!.id);  // ← and this
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Échange refusé.'), backgroundColor: C.danger));
      _load();
    }
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e'), backgroundColor: C.danger));
    }
  }
}
Future<void> _cancel(String tradeId) async {
  try {
    await supabase
        .from('trade_requests')
        .update({'status': 'cancelled'})
        .eq('id', tradeId)
        .eq('status', 'pending')   // ← add this
        .eq('from_user_id', supabase.auth.currentUser!.id);  // ← and this
    if (mounted) _load();
  } catch (_) {}
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.darkBg,
      appBar: AppBar(
        title: const Text('Mes échanges'),
        backgroundColor: C.darkBg,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : Column(
              children: [
                // Tabs
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1625),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF2D2840)),
                  ),
                  child: TabBar(
                    controller: _tabs,
                    tabs: [
                      Tab(text: 'Reçues (${_incoming.length})'),
                      Tab(text: 'Envoyées (${_outgoing.length})'),
                    ],
                    indicator: BoxDecoration(
                        color: C.gold, borderRadius: BorderRadius.circular(8)),
                    labelColor: C.textPrimary,
                    unselectedLabelColor: C.textSecondary,
                    dividerColor: Colors.transparent,
                    labelStyle: GoogleFonts.lato(
                        fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),

                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _TradeList(
                        trades: _incoming,
                        onAccept: _accept,
                        onDecline: _decline,
                        emptyLabel: 'Aucune demande reçue',
                      ),
                      _TradeList(
                        trades: _outgoing,
                        onCancel: _cancel,
                        emptyLabel: 'Aucune demande envoyée',
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ── Rich trade (TradeRequest + resolved display names) ─────────────────────────
class _RichTrade {
  final TradeRequest trade;
  final String fromUsername;
  final String toUsername;
  final bool isIncoming;

  const _RichTrade({
    required this.trade,
    required this.fromUsername,
    required this.toUsername,
    required this.isIncoming,
  });

  factory _RichTrade.fromRow(Map<String, dynamic> r, String myUid) {
    final t = TradeRequest.fromRow(r);
    return _RichTrade(
      trade: t,
      fromUsername: r['from_username'] as String,
      toUsername: r['to_username'] as String,
      isIncoming: t.toUserId == myUid,
    );
  }

  String get otherUsername => isIncoming ? fromUsername : toUsername;
}

// ── Trade list ─────────────────────────────────────────────────────────────────
class _TradeList extends StatelessWidget {
  final List<_RichTrade> trades;
  final void Function(String)? onAccept;
  final void Function(String)? onDecline;
  final void Function(String)? onCancel;
  final String emptyLabel;

  const _TradeList({
    required this.trades,
    this.onAccept,
    this.onDecline,
    this.onCancel,
    required this.emptyLabel,
  });

  @override
  Widget build(BuildContext context) {
    if (trades.isEmpty) {
      return Center(
        child: Text(emptyLabel,
            style: GoogleFonts.lato(color: C.textSecondary, fontSize: 14)),
      );
    }

    return RefreshIndicator(
      color: C.gold,
      onRefresh: () async {},
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: trades.length,
        itemBuilder: (ctx, i) => _TradeCard(
          rich: trades[i],
          onAccept: onAccept,
          onDecline: onDecline,
          onCancel: onCancel,
        ),
      ),
    );
  }
}

// ── Single trade card ──────────────────────────────────────────────────────────
class _TradeCard extends StatelessWidget {
  final _RichTrade rich;
  final void Function(String)? onAccept;
  final void Function(String)? onDecline;
  final void Function(String)? onCancel;

  const _TradeCard({
    required this.rich,
    this.onAccept,
    this.onDecline,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final t = rich.trade;
    final isPending = t.status == TradeStatus.pending;

    final (statusLabel, statusColor) = switch (t.status) {
      TradeStatus.pending => ('En attente', C.gold),
      TradeStatus.accepted => ('Accepté', C.success),
      TradeStatus.declined => ('Refusé', C.danger),
      TradeStatus.cancelled => ('Annulé', C.textSecondary),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1625),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isPending
              ? C.gold.withOpacity(0.35)
              : const Color(0xFF2D2840),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                const Icon(Icons.person_outline, color: C.gold, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    rich.isIncoming
                        ? 'De : ${rich.fromUsername}'
                        : 'À : ${rich.toUsername}',
                    style: GoogleFonts.cinzel(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                // Status badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: statusColor.withOpacity(0.4), width: 1),
                  ),
                  child: Text(statusLabel,
                      style: TextStyle(
                          color: statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ),
              ],
            ),

            const SizedBox(height: 10),
            const Divider(color: Color(0xFF2D2840), height: 1),
            const SizedBox(height: 10),

            // Items summary
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _ItemsColumn(
                    label: rich.isIncoming ? 'Il vous donne' : 'Vous donnez',
                    items: t.offeredItems,
                    color: const Color(0xFF2E7D32),
                    icon: Icons.upload_rounded,
                  ),
                ),
                Container(
                  width: 1,
                  height: 60,
                  color: const Color(0xFF2D2840),
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                ),
                Expanded(
                  child: _ItemsColumn(
                    label: rich.isIncoming ? 'Il veut recevoir' : 'Vous recevez',
                    items: t.requestedItems,
                    color: const Color(0xFF7B1010),
                    icon: Icons.download_rounded,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),
            Text(formatRelativeFr(t.createdAt),
                style: const TextStyle(
                    color: Color(0xFF8B7FBB), fontSize: 11)),

            // Actions
            if (isPending) ...[
              const SizedBox(height: 12),
              if (rich.isIncoming)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => onDecline?.call(t.id),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: C.danger,
                          side: BorderSide(
                              color: C.danger.withOpacity(0.5), width: 1),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        child: const Text('Refuser'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => onAccept?.call(t.id),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: C.success,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        child: const Text('Accepter'),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => onCancel?.call(t.id),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: C.textSecondary,
                      side: BorderSide(
                          color: C.textSecondary.withOpacity(0.3), width: 1),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text('Annuler'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Items column (what's being given/received in a trade card) ─────────────────
class _ItemsColumn extends StatelessWidget {
  final String label;
  final List<TradeItem> items;
  final Color color;
  final IconData icon;

  const _ItemsColumn({
    required this.label,
    required this.items,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 11, fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 6),
        ...items.take(3).map((item) {
          final m = item.resolve();
          return Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              m?.name ?? '#${item.numero} (${item.type})',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          );
        }),
        if (items.length > 3)
          Text('+ ${items.length - 3} autre(s)',
              style: const TextStyle(
                  color: C.textSecondary, fontSize: 10)),
      ],
    );
  }
}