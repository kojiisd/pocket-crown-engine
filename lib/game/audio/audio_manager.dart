import 'package:audioplayers/audioplayers.dart';

import '../../config/game_defaults.dart';
import '../../debug/debug_overlay.dart';

/// BGM/SEの再生を一元管理するシングルトン。
///
/// 【方針】
/// - BGMは常時1トラックのみ、ループ再生する専用のAudioPlayerを使い回す。
///   同じトラックを指定した時は再生し直さない（マップ再訪問等で毎回頭出しされるのを防ぐ）。
/// - SEは短い単発再生。専用のAudioPlayerを都度使い捨てる
///   （BGM用プレイヤーと混ぜるとBGMが一瞬途切れる事故になるため分離する）。
/// - bgmEnabled/seEnabledは唯一の真実の情報源であるGameSettings（永続化はSettingsManager）
///   の値をapplySettings()で反映する。タイトル画面はRpgGame.onLoad()より前に表示されるため、
///   各画面がSettingsManager.load()で個別にGameSettingsを読み、トグル時にここへ反映する運用。
/// - 画像ロード(asset_loader.dart)と同じ方針で、失敗はcatchしてshowDebugErrorにログするだけで
///   握りつぶさない。
class AudioManager {
  AudioManager._();
  static final AudioManager instance = AudioManager._();

  final AudioPlayer _bgmPlayer = AudioPlayer();
  bool _bgmPlayerReady = false;

  // 設定を読み込む前（タイトル画面の最初のタップなど）に鳴らないよう、設定の初期値に合わせる。
  bool _bgmEnabled = SettingsDefaults.bgmEnabled;
  bool _seEnabled = SettingsDefaults.seEnabled;

  /// 今鳴っているべきBGM（enabled=falseの間も覚えておき、再度ONにした時に再開する）。
  String? _desiredBgm;

  /// 実際に_bgmPlayerが再生中のトラック（nullなら無音）。
  String? _playingBgm;

  /// GameSettingsの値を反映する。タイトル画面の設定トグル・RpgGame.onLoad()の
  /// 両方から呼ばれる想定。
  void applySettings({required bool bgmEnabled, required bool seEnabled}) {
    _bgmEnabled = bgmEnabled;
    _seEnabled = seEnabled;
    if (!_bgmEnabled) {
      _stopActualBgm();
    } else if (_desiredBgm != null && _playingBgm != _desiredBgm) {
      _startActualBgm(_desiredBgm!);
    }
  }

  /// BGMを再生する。同じトラックが既に鳴っている時は何もしない。
  Future<void> playBgm(String assetPath) async {
    _desiredBgm = assetPath;
    if (!_bgmEnabled) return;
    if (_playingBgm == assetPath) return;
    await _startActualBgm(assetPath);
  }

  Future<void> stopBgm() async {
    _desiredBgm = null;
    await _stopActualBgm();
  }

  Future<void> _startActualBgm(String assetPath) async {
    try {
      if (!_bgmPlayerReady) {
        await _bgmPlayer.setReleaseMode(ReleaseMode.loop);
        _bgmPlayerReady = true;
      }
      await _bgmPlayer.play(AssetSource(assetPath));
      _playingBgm = assetPath;
    } catch (e, st) {
      showDebugError('AudioManager', 'BGM再生失敗 $assetPath: $e', st);
    }
  }

  Future<void> _stopActualBgm() async {
    if (_playingBgm == null) return;
    _playingBgm = null;
    try {
      await _bgmPlayer.stop();
    } catch (e, st) {
      showDebugError('AudioManager', 'BGM停止失敗: $e', st);
    }
  }

  /// SEを単発再生する。呼び出し側はawaitしなくてよい（fire-and-forget用途）。
  Future<void> playSe(String assetPath) async {
    if (!_seEnabled) return;
    AudioPlayer? p;
    try {
      p = AudioPlayer();
      await p.setReleaseMode(ReleaseMode.release);
      await p.play(AssetSource(assetPath));
      p.onPlayerComplete.first.then((_) => p?.dispose());
    } catch (e, st) {
      showDebugError('AudioManager', 'SE再生失敗 $assetPath: $e', st);
      p?.dispose();
    }
  }
}
