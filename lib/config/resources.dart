import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/services.dart' show rootBundle;

import '../debug/debug_overlay.dart';

/// リソース（配色・文言）の差し替え基盤。
///
/// 【考え方】
/// エンジン側は「既定値」を持ち、`assets/data/theme.json` と
/// `assets/data/strings.json` が**在れば上書きする**という一方向の仕組み。
/// これにより:
///   - JSONが無くても、項目が欠けていても、必ず既定値で動く
///   - 読み込み完了前（タイトル画面はRpgGame.onLoad()より前に出る）でも
///     既定値が返るので、黒画面やクラッシュにならない
///   - 利用者は変えたい項目だけをJSONに書けばよい
///
/// 【型安全性について】
/// 文言は「Dart側のメソッド署名は残したまま、本文だけデータにする」方針に
/// している（ui_text.dart 参照）。つまり呼び出し側
/// `BattleStrings.attackLog(name, damage)` はコンパイラに型検査され、
/// JSONに書くのはテンプレート `"{name} の こうげき！ {damage} のダメージ"`
/// だけ。テンプレート側のプレースホルダ誤りは
/// `test/resource_template_test.dart` が検出する。
class Res {
  const Res._();

  static Map<String, dynamic> _colors = const {};
  static Map<String, dynamic> _texts  = const {};
  static Map<String, dynamic> _game   = const {};
  static bool _loaded = false;

  /// 読み込み済みか（デバッグ表示用）。
  static bool get isLoaded => _loaded;

  /// リソースJSONを読み込む。**起動時に1回だけ呼ぶ**。
  /// ファイルが無い場合は既定値のまま動作を続ける（エラーにはしない）。
  static Future<void> load({
    String themePath   = 'assets/data/theme.json',
    String stringsPath = 'assets/data/strings.json',
    String gamePath    = 'assets/data/game.json',
  }) async {
    _colors = await _tryLoad(themePath);
    _texts  = await _tryLoad(stringsPath);
    _game   = await _tryLoad(gamePath);
    _loaded = true;
  }

  static Future<Map<String, dynamic>> _tryLoad(String path) async {
    try {
      final raw = await rootBundle.loadString(path);
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        showDebugError('Res', '$path: トップレベルがオブジェクトではない');
        return const {};
      }
      return decoded;
    } on FormatException catch (e, st) {
      // JSONの構文エラーは利用者のtypoで起きやすい。必ず見えるようにする。
      showDebugError('Res', '$path: JSONとして読めない: $e', st);
      return const {};
    } catch (_) {
      // アセット自体が無いケース。差し替えは任意なので既定値で続行する。
      return const {};
    }
  }

  /// テスト・ホットな差し替え用。JSONを経由せず直接上書きする。
  static void overrideForTest({
    Map<String, dynamic>? colors,
    Map<String, dynamic>? texts,
    Map<String, dynamic>? game,
  }) {
    if (colors != null) _colors = colors;
    if (texts  != null) _texts  = texts;
    if (game   != null) _game   = game;
    _loaded = true;
  }

  /// テスト用。読み込み状態を初期化する。
  static void resetForTest() {
    _colors = const {};
    _texts  = const {};
    _game   = const {};
    _loaded = false;
  }

  // ── ゲーム構成（game.json）──

  /// `game.json` の文字列を引く。ドット区切りで入れ子をたどれる。
  static String gameString(String key, String fallback) {
    final v = _gameNode(key);
    return v is String ? v : fallback;
  }

  /// `game.json` の文字列リストを引く。
  static List<String> gameStringList(String key, List<String> fallback) {
    final v = _gameNode(key);
    if (v is! List) return fallback;
    final out = v.whereType<String>().toList();
    return out.isEmpty ? fallback : out;
  }

  /// `game.json` の「文字列→文字列」の対応表を引く。
  static Map<String, String> gameStringMap(
      String key, Map<String, String> fallback) {
    final v = _gameNode(key);
    if (v is! Map) return fallback;
    final out = <String, String>{};
    v.forEach((k, val) {
      if (k is String && val is String) out[k] = val;
    });
    return out.isEmpty ? fallback : out;
  }

  static Object? _gameNode(String key) {
    Object? node = _game;
    for (final part in key.split('.')) {
      if (node is! Map) return null;
      node = node[part];
    }
    return node;
  }

  // ── 配色 ──

  /// `theme.json` の色を引く。未定義なら [fallback] を返す。
  /// 値は `"#RRGGBB"` または `"#AARRGGBB"` の文字列。
  static Color color(String key, Color fallback) {
    final v = _colors[key];
    if (v is! String) return fallback;
    final parsed = parseColor(v);
    if (parsed == null) {
      showDebugError('Res', 'theme.json: "$key" の色指定が不正: "$v"');
      return fallback;
    }
    return parsed;
  }

  /// 色のリスト（空のグラデーション等）。未定義・不正なら [fallback]。
  static List<Color> colorList(String key, List<Color> fallback) {
    final v = _colors[key];
    if (v is! List) return fallback;
    final out = <Color>[];
    for (final e in v) {
      final c = e is String ? parseColor(e) : null;
      if (c == null) {
        showDebugError('Res', 'theme.json: "$key" に不正な色が混ざっている');
        return fallback;
      }
      out.add(c);
    }
    return out.isEmpty ? fallback : out;
  }

  /// `"#RRGGBB"` / `"#AARRGGBB"` を解釈する。解釈できなければ null。
  static Color? parseColor(String s) {
    var hex = s.trim();
    if (hex.startsWith('#')) hex = hex.substring(1);
    if (hex.length == 6) hex = 'FF$hex';
    if (hex.length != 8) return null;
    final v = int.tryParse(hex, radix: 16);
    return v == null ? null : Color(v);
  }

  // ── 文言 ──

  /// `strings.json` の文言を引く。未定義なら [fallback]。
  /// [args] があればテンプレートの `{key}` を置換する。
  ///
  /// キーは `"battle.attackLog"` のようなドット区切りで、
  /// JSON側は入れ子（`{"battle": {"attackLog": "..."}}`）でも
  /// フラット（`{"battle.attackLog": "..."}`）でも書ける。
  static String text(String key, Map<String, Object?> args, String fallback) {
    final template = _lookupText(key) ?? fallback;
    if (args.isEmpty) return template;
    return fill(template, args);
  }

  /// 引数のない文言用の短縮形。
  static String plain(String key, String fallback) =>
      _lookupText(key) ?? fallback;

  /// `strings.json` の「文字列だけを持つオブジェクト」の配列を引く。
  /// 件数が可変の文言（あそびかたの項目など）に使う。
  /// 配列でなければ null を返す。文字列以外の値と、配列の中のオブジェクト以外の要素は無視する。
  static List<Map<String, String>>? textMapList(String key) {
    final node = _texts[key] ?? _nestedText(key);
    if (node is! List) return null;
    final out = <Map<String, String>>[];
    for (final e in node) {
      if (e is! Map) continue;
      final m = <String, String>{};
      e.forEach((k, v) {
        if (k is String && v is String) m[k] = v;
      });
      out.add(m);
    }
    return out;
  }

  static Object? _nestedText(String key) {
    Object? node = _texts;
    for (final part in key.split('.')) {
      if (node is! Map) return null;
      node = node[part];
    }
    return node;
  }

  static String? _lookupText(String key) {
    // フラット記法を優先（利用者が書きやすい方）。
    final flat = _texts[key];
    if (flat is String) return flat;

    // 入れ子をたどる。
    final node = _nestedText(key);
    return node is String ? node : null;
  }

  /// テンプレートの `{name}` を [args] で置換する。
  /// 対応する値が無いプレースホルダはそのまま残し、警告を出す
  /// （消してしまうと文が壊れた理由が分からなくなるため）。
  static String fill(String template, Map<String, Object?> args) {
    return template.replaceAllMapped(placeholder, (m) {
      final name = m.group(1)!;
      if (!args.containsKey(name)) {
        showDebugError('Res', 'テンプレートに未知のプレースホルダ {$name}: "$template"');
        return m.group(0)!;
      }
      return '${args[name]}';
    });
  }

  /// `{name}` 形式のプレースホルダ。テストからも参照する。
  static final RegExp placeholder = RegExp(r'\{(\w+)\}');
}
