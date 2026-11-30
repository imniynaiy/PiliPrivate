import 'package:PiliPlus/models_new/history/data.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

/// Device-local watch history that works without a Bilibili account.
///
/// Follows the same pattern as [LocalFavorites]: a Hive box with a reactive
/// [revision] counter so Obx widgets rebuild when the data changes.
abstract final class LocalHistory {
  static const int _maxEntries = 500;
  static late Box<dynamic> box;
  static final RxInt revision = 0.obs;

  static Future<void> init() async {
    box = await Hive.openBox<dynamic>(
      'localHistory',
      compactionStrategy: (int entries, int deletedEntries) {
        return deletedEntries > 10;
      },
    );
  }

  // ── internal helpers ──────────────────────────────────────────────────

  static const _key = 'entries';

  static List<Map<String, dynamic>> get _entries => [
    for (final raw in box.get(_key, defaultValue: <dynamic>[]) as List)
      _normalize(raw as Map),
  ];

  /// Hive deserializes nested maps as `Map<dynamic, dynamic>`, but the
  /// history models expect `Map<String, dynamic>`. Rebuild the nested
  /// `history` map so it can be parsed after the box is read from disk.
  static Map<String, dynamic> _normalize(Map raw) {
    final entry = Map<String, dynamic>.from(raw);
    final history = entry['history'];
    if (history is Map) {
      entry['history'] = Map<String, dynamic>.from(history);
    }
    return entry;
  }

  static Future<void> _save(List<Map<String, dynamic>> entries) async {
    await box.put(_key, entries);
    revision.value++;
  }

  /// Composite key that uniquely identifies a history entry, matching the
  /// format the server uses: `{business}_{oid}`.
  static String _entryKey(Map<String, dynamic> entry) {
    final history = entry['history'] as Map?;
    final business = history?['business'] ?? 'archive';
    final oid = history?['oid'] ?? entry['kid'] ?? 0;
    return '${business}_$oid';
  }

  // ── public API ────────────────────────────────────────────────────────

  /// Record or update a history entry.
  ///
  /// If an entry with the same business+oid already exists it is updated and
  /// moved to the front of the list; otherwise a new entry is prepended.
  /// The list is trimmed to [_maxEntries] most recent entries.
  static Future<void> record({
    required String? title,
    required String? cover,
    required int? oid,
    required String? bvid,
    required int? cid,
    int? epid,
    int? page,
    String? business,
    String? authorName,
    int? authorMid,
    int? progress,
    int? duration,
    String? badge,
    String? showTitle,
    int? kid,
    String? tagName,
    int? liveStatus,
    int? videos,
    String? uri,
  }) async {
    business ??= 'archive';
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final json = <String, dynamic>{
      'title': title,
      'cover': cover,
      'history': {
        'oid': oid,
        'epid': epid,
        'bvid': bvid,
        'page': page ?? 1,
        'cid': cid,
        'business': business,
      },
      'view_at': now,
      'progress': progress ?? 0,
      'duration': duration ?? 0,
      'author_name': authorName,
      'author_mid': authorMid,
      'badge': badge,
      'show_title': showTitle,
      'kid': kid ?? oid,
      'tag_name': tagName,
      'live_status': liveStatus,
      'videos': videos ?? 1,
      'uri': uri,
    };

    final key = _entryKey(json);
    // Remove existing entry with the same key (will be re-added at front).
    final entries = _entries
      ..removeWhere((e) => _entryKey(e) == key)
      ..insert(0, json);

    // Trim to cap.
    if (entries.length > _maxEntries) {
      entries.removeRange(_maxEntries, entries.length);
    }

    await _save(entries);
  }

  /// Update the progress of the most recent entry matching [oid]+[business].
  static Future<void> updateProgress({
    required int? oid,
    String? business,
    required int progress,
    int? duration,
  }) async {
    business ??= 'archive';
    final entries = _entries;
    final index = entries.indexWhere((e) {
      final h = e['history'] as Map?;
      return h?['business'] == business && h?['oid'] == oid;
    });
    if (index < 0) return;
    entries[index]['progress'] = progress;
    if (duration != null) entries[index]['duration'] = duration;
    entries[index]['view_at'] = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await _save(entries);
  }

  /// Return a page of history entries, newest first.
  ///
  /// [type] filters by business type ('all' returns everything).
  /// [offset] is the index to start from (for pagination).
  /// [ps] is the page size.
  static HistoryData list({
    String type = 'all',
    int offset = 0,
    int ps = 20,
  }) {
    var entries = _entries;
    if (type != 'all') {
      entries = entries.where((e) {
        final h = e['history'] as Map?;
        return h?['business'] == type;
      }).toList();
    }
    final page = entries.skip(offset).take(ps).toList();
    return HistoryData(
      list: page.map(HistoryItemModel.fromJson).toList(),
    );
  }

  /// Total number of entries, optionally filtered by [type].
  static int count({String type = 'all'}) {
    if (type == 'all') return _entries.length;
    return _entries.where((e) {
      final h = e['history'] as Map?;
      return h?['business'] == type;
    }).length;
  }

  /// Remove a single entry by its composite key (`{business}_{oid}`).
  static Future<void> remove(String compositeKey) async {
    final entries = _entries..removeWhere((e) => _entryKey(e) == compositeKey);
    await _save(entries);
  }

  /// Remove an entry by business + kid (matches the server delete format).
  static Future<void> removeByKid(String businessKid) async {
    final entries = _entries
      ..removeWhere((e) {
        final h = e['history'] as Map?;
        final business = h?['business'] ?? 'archive';
        final kid = e['kid'] ?? h?['oid'] ?? 0;
        return '${business}_$kid' == businessKid;
      });
    await _save(entries);
  }

  /// Clear all local history.
  static Future<void> clear() async {
    await box.put(_key, <dynamic>[]);
    revision.value++;
  }

  /// Search local history by keyword (matches title or author name).
  static HistoryData search({
    required String keyword,
    int offset = 0,
    int ps = 20,
  }) {
    final lower = keyword.toLowerCase();
    final matches = _entries.where((e) {
      final title = (e['title'] as String? ?? '').toLowerCase();
      final author = (e['author_name'] as String? ?? '').toLowerCase();
      return title.contains(lower) || author.contains(lower);
    }).toList();
    final page = matches.skip(offset).take(ps).toList();
    return HistoryData(
      list: page.map(HistoryItemModel.fromJson).toList(),
    );
  }
}
