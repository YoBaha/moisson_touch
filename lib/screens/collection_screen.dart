import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart' show C, supabase;

// ── Monster model ─────────────────────────────────────────────────────────────
enum MType { archi, boss, monstre }

class Monster {
  final int localId;
  final int? numero;
  final String name;
  final MType type;
  final int? etape;
  final String? zone;
  final String? localImg;

  const Monster({
    required this.localId,
    this.numero,
    required this.name,
    required this.type,
    this.etape,
    this.zone,
    this.localImg,
  });

  factory Monster.fromJson(Map<String, dynamic> j, int id) {
    final t = j['type'] as String;
    return Monster(
      localId:  id,
      numero:   j['numero']    as int?,
      name:     j['name']      as String,
      type:     t == 'archi' ? MType.archi : t == 'boss' ? MType.boss : MType.monstre,
      etape:    j['etape']     as int?,
      zone:     j['zone']      as String?,
      localImg: j['local_img'] as String?,
    );
  }

  /// Flutter asset path: "assets/images/monster_images/2354.png"
  String? get assetPath {
    if (localImg == null) return null;
    final filename = localImg!.replaceAll('\\', '/').split('/').last;
    if (filename.isEmpty) return null;
    return 'assets/images/monster_images/$filename';
  }

  int get dbNumero => numero ?? localId;
  String get dbType => type.name;
  String get key => '${type.name}_${numero ?? localId}';
}

// ── Collection Screen ─────────────────────────────────────────────────────────
// NOTE: No Scaffold here — MainShell owns the Scaffold.
// Structure: Column → [progress header] [sticky filter bar] [Expanded grid]
// This avoids all SliverPersistentHeader paint-extent issues caused by nested
// Scaffolds + bottom navigation bar consuming space.
class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key});

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  List<Monster> _all = [];
  Map<String, int> _quantities = {};
  bool _dataLoaded = false;

  MType? _typeFilter;
  String? _zoneFilter;
  bool? _ownedFilter;

  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final raw  = await rootBundle.loadString('assets/data/monsters.json');
    final list = json.decode(raw) as List<dynamic>;
    final monsters = list.asMap().entries
        .map((e) => Monster.fromJson(e.value as Map<String, dynamic>, e.key))
        .toList();

    final userId = supabase.auth.currentUser?.id;
    Map<String, int> quantities = {};
    if (userId != null) {
      try {
        final res = await supabase
            .from('user_collection')
            .select('monster_numero, monster_type, quantity')
            .eq('user_id', userId);
        for (final r in (res as List)) {
          final key = '${r['monster_type']}_${r['monster_numero']}';
          quantities[key] = (r['quantity'] as num?)?.toInt() ?? 1;
        }
      } catch (e) {
        debugPrint('Collection load error: $e');
      }
    }

    if (mounted) {
      setState(() {
        _all       = monsters;
        _quantities = quantities;
        _dataLoaded = true;
      });
    }
  }

  Future<void> _changeQuantity(Monster m, int delta) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;

    final current = _quantities[m.key] ?? 0;
    final newQty  = (current + delta).clamp(0, 99);

    setState(() {
      if (newQty == 0) _quantities.remove(m.key);
      else _quantities[m.key] = newQty;
    });
    HapticFeedback.lightImpact();

    try {
      if (newQty == 0) {
        await supabase
            .from('user_collection')
            .delete()
            .eq('user_id', userId)
            .eq('monster_numero', m.dbNumero)
            .eq('monster_type', m.dbType);
      } else {
        await supabase.from('user_collection').upsert(
          {
            'user_id':        userId,
            'monster_numero': m.dbNumero,
            'monster_type':   m.dbType,
            'quantity':       newQty,
            'obtained_at':    DateTime.now().toIso8601String(),
          },
          onConflict: 'user_id,monster_numero,monster_type',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (current == 0) _quantities.remove(m.key);
          else _quantities[m.key] = current;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: C.danger),
        );
      }
    }
  }

  List<Monster> get _filtered => _all.where((m) {
        if (_typeFilter != null && m.type != _typeFilter) return false;
        if (_zoneFilter != null && m.zone != _zoneFilter) return false;
        if (_ownedFilter != null) {
          final owned = (_quantities[m.key] ?? 0) > 0;
          if (_ownedFilter! != owned) return false;
        }
        if (_searchQuery.isNotEmpty &&
            !m.name.toLowerCase().contains(_searchQuery.toLowerCase())) {
          return false;
        }
        return true;
      }).toList();

  int _total(MType t)       => _all.where((m) => m.type == t).length;
  int _ownedCount(MType t)  => _all.where((m) => m.type == t && (_quantities[m.key] ?? 0) > 0).length;
  int get _totalOwned       => _quantities.values.where((q) => q > 0).length;

  // Zones now scoped to whichever type is currently selected (or all types
  // when none is selected), so Archis / Bosses / Monstres can each expose
  // their own zone chips — not just Archis.
  List<String> get _zones {
    final source = _typeFilter == null
        ? _all
        : _all.where((m) => m.type == _typeFilter);
    return source
        .where((m) => m.zone != null && m.zone!.isNotEmpty)
        .map((m) => m.zone!)
        .toSet()
        .toList()
      ..sort();
  }

  @override
  Widget build(BuildContext context) {
    final filtered  = _filtered;
    final showZones = _zones.isNotEmpty;

    // Column-based layout: no Scaffold, no SliverPersistentHeader.
    // The filter bar sticks via a plain Container — zero layout math issues.
    return ColoredBox(
      color: C.parchment,
      child: Column(
        children: [
          // ── Progress header (dark bg, scrolls away with the Column) ────────
          _buildProgressHeader(),

          // ── Sticky filter bar ──────────────────────────────────────────────
          _buildFilterBar(showZones),

          // ── Grid or loading / empty state ──────────────────────────────────
          Expanded(
            child: !_dataLoaded
                ? const Center(child: CircularProgressIndicator(color: C.gold))
                : filtered.isEmpty
                    ? _buildEmpty()
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.68,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, i) => _MonsterCard(
                          monster:  filtered[i],
                          quantity: _quantities[filtered[i].key] ?? 0,
                          onAdd:    () => _changeQuantity(filtered[i],  1),
                          onRemove: () => _changeQuantity(filtered[i], -1),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  // ── Progress Header ────────────────────────────────────────────────────────
  Widget _buildProgressHeader() {
    final total = _all.length;
    final owned = _totalOwned;
    final pct   = total == 0 ? 0.0 : owned / total;

    return Container(
      color: C.darkBg,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Progression Ocre',
              style: GoogleFonts.cinzelDecorative(
                  color: C.goldLight, fontSize: 12, fontWeight: FontWeight.w600)),
          Text('$owned / $total',
              style: GoogleFonts.lato(
                  color: C.goldLight, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: pct, minHeight: 8,
            backgroundColor: C.darkCard,
            valueColor: const AlwaysStoppedAnimation<Color>(C.gold),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _ProgPill('Archis',   const TypeIcon(type: MType.archi,   size: 12), C.gold,   _ownedCount(MType.archi),   _total(MType.archi))),
          const SizedBox(width: 8),
          Expanded(child: _ProgPill('Boss',     const TypeIcon(type: MType.boss,    size: 12), C.danger, _ownedCount(MType.boss),    _total(MType.boss))),
          const SizedBox(width: 8),
          Expanded(child: _ProgPill('Monstres', const TypeIcon(type: MType.monstre, size: 12), C.blue,   _ownedCount(MType.monstre), _total(MType.monstre))),
        ]),
      ]),
    );
  }

  Widget _ProgPill(String label, Widget icon, Color color, int owned, int total) {
    final pct = total == 0 ? 0.0 : owned / total;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: C.darkCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          icon,
          const SizedBox(width: 4),
          Text(label, style: GoogleFonts.lato(color: color, fontSize: 10, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct, minHeight: 5,
            backgroundColor: C.darkBg,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        const SizedBox(height: 4),
        Text('$owned / $total', style: GoogleFonts.lato(color: C.textSecondary, fontSize: 10)),
      ]),
    );
  }

  // ── Filter Bar (sticky via Column — no sliver needed) ──────────────────────
  Widget _buildFilterBar(bool showZones) {
    return Material(
      color: C.parchment,
      elevation: 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 1, color: C.parchmentBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v),
              style: GoogleFonts.lato(fontSize: 13, color: C.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Rechercher un monstre...',
                prefixIcon: const Icon(Icons.search, size: 18, color: C.textSecondary),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 16, color: C.textSecondary),
                        onPressed: () => setState(() {
                          _searchCtrl.clear();
                          _searchQuery = '';
                        }),
                      ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                _Chip('Tous',
                    null == _typeFilter && _ownedFilter == null,
                    () => setState(() { _typeFilter = null; _ownedFilter = null; _zoneFilter = null; }),
                    C.textSecondary),
                const SizedBox(width: 6),
                _Chip('Archis', _typeFilter == MType.archi,
                    () => setState(() { _typeFilter = _typeFilter == MType.archi ? null : MType.archi; _zoneFilter = null; }),
                    C.gold),
                const SizedBox(width: 6),
                _Chip('Boss', _typeFilter == MType.boss,
                    () => setState(() { _typeFilter = _typeFilter == MType.boss ? null : MType.boss; _zoneFilter = null; }),
                    C.danger),
                const SizedBox(width: 6),
                _Chip('Monstres', _typeFilter == MType.monstre,
                    () => setState(() { _typeFilter = _typeFilter == MType.monstre ? null : MType.monstre; _zoneFilter = null; }),
                    C.blue),
                const SizedBox(width: 10),
                Container(width: 1, height: 18, color: C.parchmentBorder),
                const SizedBox(width: 10),
                _Chip('✓ Obtenus', _ownedFilter == true,
                    () => setState(() => _ownedFilter = _ownedFilter == true ? null : true),
                    C.success),
                const SizedBox(width: 6),
                _Chip('✗ Manquants', _ownedFilter == false,
                    () => setState(() => _ownedFilter = _ownedFilter == false ? null : false),
                    C.danger),
              ]),
            ),
          ),
          if (showZones && _zones.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 12, right: 12, bottom: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  const Icon(Icons.map_outlined, size: 11, color: C.textSecondary),
                  const SizedBox(width: 6),
                  ..._zones.map((z) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _Chip(z, _zoneFilter == z,
                        () => setState(() => _zoneFilter = _zoneFilter == z ? null : z),
                        C.blue, small: true),
                  )),
                ]),
              ),
            ),
          const Divider(height: 1, color: C.parchmentBorder),
        ],
      ),
    );
  }

  Widget _Chip(String label, bool selected, VoidCallback onTap, Color color, {bool small = false}) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: small ? 8 : 10, vertical: small ? 4 : 6),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.15) : C.parchmentDark,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color : C.parchmentBorder, width: selected ? 1.5 : 1),
        ),
        child: Text(label,
            style: GoogleFonts.lato(
              fontSize: small ? 10 : 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? color : C.textSecondary,
            )),
      ),
    );
  }

  Widget _buildEmpty() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.search_off, size: 52, color: C.parchmentBorder),
          const SizedBox(height: 12),
          Text('Aucun monstre trouvé',
              style: GoogleFonts.cinzelDecorative(color: C.textSecondary, fontSize: 14)),
          const SizedBox(height: 6),
          Text('Modifie les filtres ou la recherche.',
              style: GoogleFonts.lato(color: C.textSecondary, fontSize: 12)),
        ]),
      );
}

// ── Monster Card ──────────────────────────────────────────────────────────────
class _MonsterCard extends StatelessWidget {
  final Monster monster;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  const _MonsterCard({
    required this.monster,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final owned   = quantity > 0;
    final surplus = (quantity - 1).clamp(0, 98);

    final borderColor = owned
        ? C.success
        : monster.type == MType.archi
            ? C.goldLight
            : monster.type == MType.boss
                ? C.danger.withOpacity(0.5)
                : C.parchmentBorder;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: owned ? C.success.withOpacity(0.08) : C.parchmentDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: owned ? 2 : 1.5),
        boxShadow: owned
            ? [BoxShadow(color: C.success.withOpacity(0.18), blurRadius: 8, spreadRadius: 1)]
            : [BoxShadow(color: Colors.brown.withOpacity(0.07), blurRadius: 4, offset: const Offset(0, 2))],
      ),
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Center(child: _MonsterImage(monster: monster, owned: owned)),
                Positioned(top: 5, left: 5, child: _TypeDot(monster.type)),
                if (surplus > 0)
                  Positioned(
                    top: 4, right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(color: C.blue, borderRadius: BorderRadius.circular(8)),
                      child: Text('+$surplus',
                          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(monster.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.lato(
                    fontSize: 10, fontWeight: FontWeight.w700,
                    color: owned ? C.success : C.textPrimary, height: 1.2,
                  )),
              const SizedBox(height: 3),
              if (monster.etape != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: C.gold.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: C.gold.withOpacity(0.4), width: 0.8),
                  ),
                  child: Text('Étape ${monster.etape}',
                      style: GoogleFonts.lato(fontSize: 8.5, fontWeight: FontWeight.w700, color: C.goldDark)),
                ),
              if (monster.zone != null) ...[
                const SizedBox(height: 2),
                Text(monster.zone!,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.lato(fontSize: 8.5, color: C.textSecondary)),
              ],
            ]),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(6, 5, 6, 7),
            child: Row(children: [
              if (owned) ...[
                Expanded(child: _QtyBtn(icon: Icons.remove, color: C.danger, onTap: onRemove)),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: _QtyBtn(
                  icon: Icons.add,
                  color: owned ? C.blue : C.success,
                  onTap: onAdd,
                  label: owned ? null : 'OK',
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

// ── Monster Image ─────────────────────────────────────────────────────────────
class _MonsterImage extends StatelessWidget {
  final Monster monster;
  final bool owned;
  const _MonsterImage({required this.monster, required this.owned});

  Widget _fallback() {
    return Opacity(
      opacity: owned ? 0.85 : 0.45,
      child: TypeIcon(type: monster.type, size: 36),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = monster.assetPath;
    if (path == null) return _fallback();
    return Opacity(
      opacity: owned ? 1.0 : 0.45,
      child: Image.asset(
        path, width: 52, height: 52, fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _fallback(),
      ),
    );
  }
}

// ── Qty button ────────────────────────────────────────────────────────────────
class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? label;
  const _QtyBtn({required this.icon, required this.color, required this.onTap, this.label});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 26,
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withOpacity(0.5)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 13, color: color),
          if (label != null) ...[
            const SizedBox(width: 2),
            Text(label!, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
          ],
        ]),
      ),
    );
  }
}

// ── Type dot ──────────────────────────────────────────────────────────────────
// Small corner badge on each card. Shows the real archi/monstre artwork, or a
// crown for bosses — no more generic star/medal/bug emoji standing in for type.
class _TypeDot extends StatelessWidget {
  final MType type;
  const _TypeDot(this.type);
  @override
  Widget build(BuildContext context) {
    final color = type == MType.archi ? C.gold : type == MType.boss ? C.danger : C.blue;
    return Container(
      width: 18, height: 18,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Center(child: TypeIcon(type: type, size: 12, light: true)),
    );
  }
}

// ── Type icon ─────────────────────────────────────────────────────────────────
// Single source of truth for "what does this type look like".
// - archi   → assets/images/arch.png
// - monstre → assets/images/monster_icon.png
// - boss    → 👑 crown
// `light` swaps the fallback icon color for use on a colored badge background.
class TypeIcon extends StatelessWidget {
  final MType type;
  final double size;
  final bool light;

  const TypeIcon({super.key, required this.type, this.size = 20, this.light = false});

  @override
  Widget build(BuildContext context) {
    switch (type) {
      case MType.boss:
        return Text('👑', style: TextStyle(fontSize: size));
      case MType.archi:
        return Image.asset(
          'assets/images/arch.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) =>
              Icon(Icons.auto_awesome, size: size, color: light ? Colors.white : C.gold),
        );
      case MType.monstre:
        return Image.asset(
          'assets/images/monster_icon.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) =>
              Icon(Icons.pets, size: size, color: light ? Colors.white : C.blue),
        );
    }
  }
}