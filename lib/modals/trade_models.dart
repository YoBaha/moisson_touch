import 'dart:convert';
import 'package:flutter/services.dart';
import '../screens/collection_screen.dart' show Monster, MType;

// ── Monster catalog ────────────────────────────────────────────────────────────
// Collection_screen loads monsters.json into its own private State. The trade
// screens need name/image lookups too, so this is a small cached singleton
// that loads the same JSON once and exposes it by (type, numero) key.
class MonsterCatalog {
  MonsterCatalog._();
  static final MonsterCatalog instance = MonsterCatalog._();

  List<Monster> _all = [];
  Map<String, Monster> _byKey = {};
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final raw = await rootBundle.loadString('assets/data/monsters.json');
    final list = json.decode(raw) as List<dynamic>;
    _all = list
        .asMap()
        .entries
        .map((e) => Monster.fromJson(e.value as Map<String, dynamic>, e.key))
        .toList();
    _byKey = {for (final m in _all) '${m.type.name}_${m.dbNumero}': m};
    _loaded = true;
  }

  Monster? find(String type, int numero) => _byKey['${type}_$numero'];
}

// ── Trade item ─────────────────────────────────────────────────────────────────
// {numero, type, qty} as stored in the offered_items / requested_items jsonb columns.
class TradeItem {
  final int numero;
  final String type;
  final int qty;

  const TradeItem({required this.numero, required this.type, required this.qty});

  factory TradeItem.fromJson(Map<String, dynamic> j) => TradeItem(
        numero: (j['numero'] as num).toInt(),
        type: j['type'] as String,
        qty: (j['qty'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {'numero': numero, 'type': type, 'qty': qty};

  Monster? resolve() => MonsterCatalog.instance.find(type, numero);
}

// ── Trade request ────────────────────────────────────────────────────────────
enum TradeStatus { pending, accepted, declined, cancelled }

TradeStatus _statusFromString(String s) => TradeStatus.values.firstWhere(
      (v) => v.name == s,
      orElse: () => TradeStatus.pending,
    );

class TradeRequest {
  final String id;
  final String fromUserId;
  final String toUserId;
  final List<TradeItem> offeredItems; // what fromUser gives
  final List<TradeItem> requestedItems; // what fromUser wants from toUser
  final TradeStatus status;
  final DateTime createdAt;

  const TradeRequest({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.offeredItems,
    required this.requestedItems,
    required this.status,
    required this.createdAt,
  });

  factory TradeRequest.fromRow(Map<String, dynamic> r) {
    List<TradeItem> parseItems(dynamic raw) {
      if (raw == null) return [];
      final list = raw is String ? json.decode(raw) as List<dynamic> : raw as List<dynamic>;
      return list.map((e) => TradeItem.fromJson(e as Map<String, dynamic>)).toList();
    }

    return TradeRequest(
      id: r['id'] as String,
      fromUserId: r['from_user_id'] as String,
      toUserId: r['to_user_id'] as String,
      offeredItems: parseItems(r['offered_items']),
      requestedItems: parseItems(r['requested_items']),
      status: _statusFromString(r['status'] as String? ?? 'pending'),
      createdAt: DateTime.parse(r['created_at'] as String),
    );
  }
}

// ── Relative time (French) ─────────────────────────────────────────────────────
String formatRelativeFr(DateTime dt) {
  final diff = DateTime.now().toUtc().difference(dt.toUtc());
  if (diff.inMinutes < 1) return "À l'instant";
  if (diff.inMinutes < 60) {
    return 'Il y a ${diff.inMinutes} minute${diff.inMinutes > 1 ? 's' : ''}';
  }
  if (diff.inHours < 24) {
    return 'Il y a ${diff.inHours} heure${diff.inHours > 1 ? 's' : ''}';
  }
  if (diff.inDays < 30) {
    return 'Il y a ${diff.inDays} jour${diff.inDays > 1 ? 's' : ''}';
  }
  final months = (diff.inDays / 30).floor();
  return 'Il y a $months mois';
}

// ── Trade board entry ────────────────────────────────────────────────────────
// One row of the public.trade_matches view. Counts are REAL matches computed
// against the current user — not raw totals:
//   canGive    = my surplus monsters that this person doesn't own at all
//   canReceive = their surplus monsters that I don't own at all
class TradeBoardEntry {
  final String userId;
  final String username;
  final DateTime lastSeen;
  final int canGive;
  final int canReceive;

  const TradeBoardEntry({
    required this.userId,
    required this.username,
    required this.lastSeen,
    required this.canGive,
    required this.canReceive,
  });

  factory TradeBoardEntry.fromRow(Map<String, dynamic> r) => TradeBoardEntry(
        userId: r['other_user_id'] as String,
        username: (r['username'] as String?) ?? 'Joueur',
        lastSeen: DateTime.parse(r['last_seen'] as String),
        canGive: (r['can_give_count'] as num?)?.toInt() ?? 0,
        canReceive: (r['can_receive_count'] as num?)?.toInt() ?? 0,
      );

  int get total => canGive + canReceive;
}