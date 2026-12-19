import 'dart:async';

/// タイプライター式メッセージログ。
/// キューへの追加・1文字ずつの表示・スキップのロジックを
/// UIウィジェットから分離したもの。表示（Text列の構築）は呼び出し側が行う。
///
/// 【使い方】(battle_overlay.dart 参照)
///   _log = TypewriterLog(
///     speedMsGetter: () => kMsgSpeedMs[game.settings.msgSpeed.clamp(1, 5)],
///     onChanged: () { if (mounted) setState(() {}); },
///   );
///   _log.add('メッセージ');   // キューに積む（表示中なら順番待ち）
///   _log.skip();              // タップ時: 現在行を全文表示して次へ
///   _log.dispose();           // Stateのdispose()で必ず呼ぶ（タイマー解放）
///
/// 【挙動仕様】
///   - 速度テーブルの値は「1文字あたりのms」。0は瞬間表示。
///   - 1行表示し終えたら180ms置いて次のキューへ。瞬間表示時は80ms。
///   - 保持行数の上限を超えたら古い行から消える。
class TypewriterLog {
  TypewriterLog({
    required this.speedMsGetter,
    required this.onChanged,
    this.maxLines = 4,
  });

  /// 1文字あたりのms（0=瞬間）を返す。設定変更を即反映するためgetter渡し。
  final int Function() speedMsGetter;

  /// 表示内容が変わるたびに呼ばれる。UI側はここでsetStateする
  /// （mountedチェックはUI側の責務）。
  final void Function() onChanged;

  final int maxLines;

  /// 現在表示中の行（タイピング途中の行を含む）。UI側はこれを描画する。
  final List<String> lines = [];

  final List<String> _queue = [];
  bool _typing = false;
  Timer? _timer;
  String _full = '';
  int _idx = 0;

  bool get isTyping => _typing;

  void add(String msg) {
    _queue.add(msg);
    if (!_typing) _next();
  }

  void _next() {
    if (_queue.isEmpty) {
      _typing = false;
      return;
    }
    _typing = true;
    _full = _queue.removeAt(0);
    _idx = 0;
    lines.add('');
    if (lines.length > maxLines) lines.removeAt(0);
    onChanged();

    final spd = speedMsGetter();
    if (spd == 0) {
      // 瞬間表示
      lines[lines.length - 1] = _full;
      onChanged();
      _timer = Timer(const Duration(milliseconds: 80), _next);
    } else {
      _timer = Timer.periodic(Duration(milliseconds: spd), (timer) {
        _idx++;
        lines[lines.length - 1] =
            _full.substring(0, _idx.clamp(0, _full.length));
        onChanged();
        if (_idx >= _full.length) {
          timer.cancel();
          _timer = Timer(const Duration(milliseconds: 180), _next);
        }
      });
    }
  }

  /// タップで現在の行を全文表示にスキップし、次のキューへ進む。
  void skip() {
    if (!_typing) return;
    _timer?.cancel();
    if (lines.isNotEmpty) {
      lines[lines.length - 1] = _full;
    }
    onChanged();
    _next();
  }

  void dispose() {
    _timer?.cancel();
  }
}
