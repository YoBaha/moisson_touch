import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main.dart' show C, supabase;
import 'package:moisson_touch/modals/trade_models.dart';
import '../screens/collection_screen.dart' show Monster;

// Raw collection row from Supabase
class _CollectionRow {
  final int numero;
  final String type;
  final int quantity;

  const _CollectionRow(
      {required this.numero, required this.type, required this.quantity});

  factory _CollectionRow.fromRow(Map<String, dynamic> r) => _CollectionRow(
        numero: (r['monster_numero'] as num).toInt(),
        type: r['monster_type'] as String,
        quantity: (r['quantity'] as num?)?.toInt() ?? 1,
      );

  String get key => '${type}_$numero';
}

class TradeDetailScreen extends StatefulWidget {
  final TradeBoardEntry entry;

  const TradeDetailScreen({super.key, required this.entry});

  @override
  State<TradeDetailScreen> createState() => _TradeDetailScreenState();
}

class _TradeDetailScreenState extends State<TradeDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  // My surplus monsters the other user doesn't have
  List<_ResolvedItem> _iCanGive = [];
  // Their surplus monsters I don't have
  List<_ResolvedItem> _iCanReceive = [];

  // Selected items on each side
  final Set<String> _selectedGive = {};
  final Set<String> _selectedReceive = {};

  bool _loading = true;
  bool _submitting = false;
  String? _error;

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
    setState(() { _loading = true; _error = null; });
    try {
      await MonsterCatalog.instance.ensureLoaded();
      final uid = supabase.auth.currentUser!.id;
      final otherId = widget.entry.userId;

      // Fetch both collections in parallel
      final results = await Future.wait([
        supabase
            .from('user_collection')
            .select('monster_numero, monster_type, quantity')
            .eq('user_id', uid),
        supabase
            .from('user_collection')
            .select('monster_numero, monster_type, quantity')
            .eq('user_id', otherId),
      ]);

      final myRows = (results[0] as List)
          .map((r) => _CollectionRow.fromRow(r as Map<String, dynamic>))
          .toList();
      final theirRows = (results[1] as List)
          .map((r) => _CollectionRow.fromRow(r as Map<String, dynamic>))
          .toList();

      final myKeys = {for (final r in myRows) r.key};
      final theirKeys = {for (final r in theirRows) r.key};

      // What I can give: my surplus (qty > 1) that they don't own
      final canGive = myRows
          .where((r) => r.quantity > 1 && !theirKeys.contains(r.key))
          .map((r) => _ResolvedItem.fromRow(r))
          .where((r) => r.monster != null)
          .toList();

      // What I can receive: their surplus (qty > 1) that I don't own
      final canReceive = theirRows
          .where((r) => r.quantity > 1 && !myKeys.contains(r.key))
          .map((r) => _ResolvedItem.fromRow(r))
          .where((r) => r.monster != null)
          .toList();

      // Sort by type then name
      for (final list in [canGive, canReceive]) {
        list.sort((a, b) {
          final t = a.monster!.type.name.compareTo(b.monster!.type.name);
          return t != 0 ? t : a.monster!.name.compareTo(b.monster!.name);
        });
      }

      if (!mounted) return;
      setState(() {
        _iCanGive = canGive;
        _iCanReceive = canReceive;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _submitTrade() async {
    if (_selectedGive.isEmpty || _selectedReceive.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sélectionne au moins 1 monstre de chaque côté.')));
      return;
    }

    setState(() => _submitting = true);
    try {
      final offeredItems = _iCanGive
          .where((r) => _selectedGive.contains(r.key))
          .map((r) => {'numero': r.numero, 'type': r.type, 'qty': 1})
          .toList();

      final requestedItems = _iCanReceive
          .where((r) => _selectedReceive.contains(r.key))
          .map((r) => {'numero': r.numero, 'type': r.type, 'qty': 1})
          .toList();

      await supabase.from('trade_requests').insert({
        'from_user_id': supabase.auth.currentUser!.id,
        'to_user_id': widget.entry.userId,
        'offered_items': offeredItems,
        'requested_items': requestedItems,
      });
debugPrint('Trade inserted OK');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Demande d\'échange envoyée !'),
          backgroundColor: C.success));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur : $e'), backgroundColor: C.danger));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSelection = _selectedGive.isNotEmpty && _selectedReceive.isNotEmpty;

    return Scaffold(
      backgroundColor: C.darkBg,
      appBar: AppBar(
        title: Text(widget.entry.username),
        backgroundColor: C.darkBg,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : _error != null
              ? Center(
                  child: Text(_error!,
                      style: const TextStyle(color: C.danger)))
              : Column(
                  children: [
                    // Summary chips
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Row(
                        children: [
                          _SummaryChip(
                              count: _iCanGive.length,
                              label: 'à donner',
                              color: const Color(0xFF2E7D32)),
                          const SizedBox(width: 8),
                          _SummaryChip(
                              count: _iCanReceive.length,
                              label: 'à recevoir',
                              color: const Color(0xFF7B1010)),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Tabs
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1625),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: const Color(0xFF2D2840), width: 1),
                      ),
                      child: TabBar(
                        controller: _tabs,
                        tabs: [
                          Tab(
                              text:
                                  'Je donne (${_selectedGive.length}/${_iCanGive.length})'),
                          Tab(
                              text:
                                  'Je reçois (${_selectedReceive.length}/${_iCanReceive.length})'),
                        ],
                        indicator: BoxDecoration(
                            color: C.gold,
                            borderRadius: BorderRadius.circular(8)),
                        labelColor: C.textPrimary,
                        unselectedLabelColor: C.textSecondary,
                        dividerColor: Colors.transparent,
                        labelStyle: GoogleFonts.lato(
                            fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Lists
                    Expanded(
                      child: TabBarView(
                        controller: _tabs,
                        children: [
                          _MonsterList(
                            items: _iCanGive,
                            selected: _selectedGive,
                            accentColor: const Color(0xFF2E7D32),
                            emptyLabel: 'Aucun monstre à offrir à cet utilisateur.',
                            onToggle: (key) => setState(() {
                              _selectedGive.contains(key)
                                  ? _selectedGive.remove(key)
                                  : _selectedGive.add(key);
                            }),
                          ),
                          _MonsterList(
                            items: _iCanReceive,
                            selected: _selectedReceive,
                            accentColor: const Color(0xFF7B1010),
                            emptyLabel:
                                'Cet utilisateur n\'a rien de surplus qui vous intéresse.',
                            onToggle: (key) => setState(() {
                              _selectedReceive.contains(key)
                                  ? _selectedReceive.remove(key)
                                  : _selectedReceive.add(key);
                            }),
                          ),
                        ],
                      ),
                    ),

                    // CTA
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed:
                                (hasSelection && !_submitting) ? _submitTrade : null,
                            icon: _submitting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: C.textPrimary))
                                : const Icon(Icons.swap_horiz_rounded),
                            label: Text(hasSelection
                                ? 'Proposer l\'échange (${_selectedGive.length} ↔ ${_selectedReceive.length})'
                                : 'Sélectionne des monstres des deux côtés'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  hasSelection ? C.gold : Colors.grey.shade700,
                              foregroundColor: C.textPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

// ── Resolved item (row + Monster name/type) ────────────────────────────────────
class _ResolvedItem {
  final int numero;
  final String type;
  final int quantity;
  final Monster? monster;

  const _ResolvedItem(
      {required this.numero,
      required this.type,
      required this.quantity,
      required this.monster});

  factory _ResolvedItem.fromRow(_CollectionRow r) => _ResolvedItem(
        numero: r.numero,
        type: r.type,
        quantity: r.quantity,
        monster: MonsterCatalog.instance.find(r.type, r.numero),
      );

  String get key => '${type}_$numero';
}

Widget _imgFallback() => Container(
      width: 42, height: 42,
      decoration: BoxDecoration(
        color: const Color(0xFF2D2840),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Icon(Icons.image_not_supported, color: C.textSecondary, size: 20),
    );

// ── Monster list ───────────────────────────────────────────────────────────────
class _MonsterList extends StatelessWidget {
  final List<_ResolvedItem> items;
  final Set<String> selected;
  final Color accentColor;
  final String emptyLabel;
  final ValueChanged<String> onToggle;

  const _MonsterList({
    required this.items,
    required this.selected,
    required this.accentColor,
    required this.emptyLabel,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(emptyLabel,
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(color: C.textSecondary, fontSize: 13)),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      itemCount: items.length,
      itemBuilder: (ctx, i) {
        final item = items[i];
        final isSelected = selected.contains(item.key);
        final m = item.monster!;

        return GestureDetector(
          onTap: () => onToggle(item.key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: isSelected
                  ? accentColor.withOpacity(0.18)
                  : const Color(0xFF1A1625),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected ? accentColor : const Color(0xFF2D2840),
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                // Thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: m.assetPath != null
                      ? Image.asset(
                          m.assetPath!,
                          width: 42,
                          height: 42,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => _imgFallback(),
                        )
                      : _imgFallback(),
                ),
                const SizedBox(width: 12),

                // Name + type chip
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.name,
                          style: GoogleFonts.lato(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13)),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          _TypeBadge(type: item.type),
                          if (item.quantity > 1) ...[
                            const SizedBox(width: 6),
                            Text('×${item.quantity}',
                                style: const TextStyle(
                                    color: C.textSecondary, fontSize: 11)),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Checkbox
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: isSelected ? accentColor : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                        color: isSelected
                            ? accentColor
                            : const Color(0xFF4D4560),
                        width: 1.5),
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TypeBadge extends StatelessWidget {
  final String type;
  const _TypeBadge({required this.type});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (type) {
      'archi' => ('Archi', const Color(0xFF9C27B0)),
      'boss' => ('Boss', const Color(0xFFC94A3F)),
      _ => ('Monstre', const Color(0xFF3A6EA5)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
          color: color.withOpacity(0.2),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: color.withOpacity(0.5), width: 1)),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 10, fontWeight: FontWeight.w700)),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final int count;
  final String label;
  final Color color;

  const _SummaryChip(
      {required this.count, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4), width: 1),
      ),
      child: Text('$count $label',
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}