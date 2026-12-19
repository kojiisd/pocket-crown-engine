# Pocket Crown

**リソースを差し替えるだけで、自分のRPGが作れる 2D RPG エンジン**（Flutter + [Flame](https://flame-engine.org/)）

Dart のコードを 1 行も書かずに、キャラクター・敵・まほう・どうぐ・装備・マップ・
配色・文言・BGM まで JSON と画像の差し替えで変えられます。
このリポジトリには、エンジンと、それを使った作例である **Pocket Crown** 本体が入っています。

---

## できること

### エンジンの機能

- **フィールド探索** — グリッド移動、壁・水の当たり判定、マップ間ワープ、ランダムエンカウント
- **ターン制戦闘** — 最大 4 人パーティ vs 最大 4 体の敵
  - 敵は種類ごとにグループ化され、単体／グループ／全体の対象範囲を持つ
  - 状態異常（毒・麻痺・攻撃/防御バフ・デバフ）
  - 生存メンバーで経験値を頭割り、キャラごとの成長率
- **まほう・どうぐ・装備** — すべて JSON 定義。効果は組み合わせ自由（後述）
- **NPC** — 会話・ショップ・宿屋・仲間加入・蘇生
- **セーブ／ロード** — ネイティブ・Web の両対応（保存先は自動で切り替え）
- **サウンド** — マップごとの BGM、主要な効果音（初期状態は OFF。タイトルの「設定」で ON にできる）
- **タイトル画面・ゲームオーバー演出・デモプレイモード**
- **あそびかた（操作説明）** — ニューゲームの最初に1回だけ表示。項目は `strings.json` の `howToPlay.sections` で自由に増減できる

### まだ無いもの（正直に）

公開にあたって、**できないことも明記しておきます**。

- **ストーリー進行の管理がありません。** NPC の会話文は固定で、「A を倒したら B が喋る」
  といったフラグ管理の仕組みがまだありません。
- **ボス戦・ゲームクリアの概念がありません。**
- **マップは 2 枚だけ**（草原・町）。ダンジョンはデータ・分岐の土台のみで、専用素材は未実装。
- **戦闘中の蘇生手段がありません**（宿屋と蘇生 NPC でフィールド上から復帰します）。
- **効果の「種類」を増やすにはエンジンの改修が必要です**（後述）。

---

## 動かす

```bash
flutter pub get

# Web（一番手軽）
flutter run -d chrome

# Android 実機・エミュレータ
flutter run
```

Flutter SDK が未導入なら https://docs.flutter.dev/get-started/install から。
動作確認しているのは **Flutter 3.47.2**（CI もこのバージョンで固定）です。

### テスト

```bash
flutter test
```

アセットの規格・リソースの整合性・戦闘ロジックを検証します。

---

## 自分のゲームに作り替える

**`assets/` を差し替えるだけです。** `lib/` は触りません。

```
assets/
├── data/
│   ├── game.json            ← マップ一覧・開始マップ・BGM の対応
│   ├── theme.json           ← 配色
│   ├── strings.json         ← 画面に出る全文言
│   ├── characters.json      ← 主人公・仲間
│   ├── enemies.json         ← 敵
│   ├── spells.json          ← まほう
│   ├── items.json           ← どうぐ
│   ├── equipment.json       ← 武器・防具
│   ├── status_effects.json  ← 状態異常
│   └── map_*.json           ← マップ（地形・NPC・出現する敵）
├── images/                  ← スプライト
└── audio/                   ← BGM・効果音
```

### 「上書き」方式なので、全部書く必要はありません

`theme.json` / `strings.json` / `game.json` は、**書いた項目だけがエンジンの既定値を上書き**
します。ファイルごと削除しても既定値で動きます。まず色を 1 つだけ変えてみる、
といった始め方ができます。

### 世界観に合わせて呼び名を変える

「まほう」を「スキル」や「電脳干渉」に変えたければ、`strings.json` を書き換えるだけです。

```json
{
  "battle": {
    "cmdMagic": "⚡ スキル",
    "castSpell": "{caster} は {spell}を はつどうした！"
  }
}
```

`{caster}` のような波かっこはプレースホルダで、実行時に値が入ります。
**使える名前は文言ごとに決まっています**（`lib/config/ui_text.dart` 参照）。
名前を間違えると `{typo}` がそのまま画面に残るので、書き換えたら `flutter test` を回してください。
`test/resource_template_test.dart` が全テンプレートを検査します。

### まほう・どうぐの「効果」は組み合わせ自由

効果は配列で、**上から順に適用されます**。

```json
"drain": {
  "name": "ドレイン",
  "mpCost": 8,
  "target": "enemy",
  "targetScope": "single",
  "effects": [
    { "type": "damage",  "power": 2.0 },
    { "type": "drainHp", "ratio": 0.5 }
  ]
}
```

これで「敵にダメージを与え、その半分を自分が吸収する」まほうができます。
エンジンの改修は不要です。

使える効果（**これを増やす時だけ Dart の改修が必要**）:

| type | パラメータ | 意味 |
|---|---|---|
| `damage` | `power` | 攻撃力に依存するダメージ |
| `fixedDamage` | `amount` | ステータスに依存しない固定ダメージ |
| `heal` | `amount`, `variance` | HP 回復（`variance` で量をぶれさせる） |
| `healMp` | `amount` | MP 回復 |
| `applyStatus` | `statusId` | 状態異常・強化の付与 |
| `cureStatus` | `statusId` | 状態異常の治療（省略時は有害なもの全部） |
| `drainHp` | `ratio` | 与えたダメージの一部を吸収 |

`target` は `enemy` / `ally` / `self`、`targetScope` は `single` / `group` / `all` です。

### スプライトの規格

キャラクターは **1024×1024 px、1 セル 256×256 px の 4×4 シート**です。

```
      列0(静止) 列1(歩A) 列2(歩B) 列3(歩C)
行0 →   下向き
行1 →   左向き
行2 →   右向き
行3 →   上向き
```

敵は 192×64 px（3 列 × 1 行、1 セル 64×64 px）。
PNG・WebP どちらも使えます。**コード側で向きや順番の補正はしません**ので、
この並びちょうどで作ってください。

`characters.json` の `"sprite"` にファイル名を書けば切り替わります。
読み込めなかった場合は主人公の絵にフォールバックするので、1 人ずつ差し替えられます。

マップの NPC と移動地点にも絵を付けられます（`map_*.json`）。

| 書く場所 | キー | 描かれるもの |
| --- | --- | --- |
| `npcs` | `"sprite"` | キャラクターと同じ 4×4 シートの、下向き・静止のコマ |
| `npcs` | `"image"` | 1 枚の絵（ほこらなどの物、正面を向いた人物など）をマスいっぱいに |
| `warps` | `"image"` | 移動地点の目印（フィールド上の町など）をマスいっぱいに |

- 仲間になる NPC（`"role": "recruit"`）は、`"sprite"` を書かなければ、仲間になるキャラの `characters.json` の絵を使います。
- 絵が無い・読めない NPC は `"icon"` の絵文字で描きます。1 人ずつ差し替えられます。
- 1 枚の絵は 256×256 px（キャラクターの 1 セルと同じ大きさ）で、背景を透過して作ってください。

---

## 設計

```
lib/
├── config/     設定・リソース層（他の層に依存しない）
│   ├── resources.dart     JSON による差し替えの基盤
│   ├── app_colors.dart    配色（theme.json で上書き可）
│   ├── ui_text.dart       文言（strings.json で上書き可）
│   ├── asset_paths.dart   アセット名・マップ一覧（game.json で上書き可）
│   ├── tuning.dart        見た目・操作感の調整値
│   └── game_defaults.dart ゲーム内容の初期値
├── game/       ゲームロジック層（ui/ に依存しない）
│   ├── battle/   戦闘の計算・描画（battle_system.dart は UI 非依存の純ロジック）
│   ├── world/    マップ描画・プレイヤー移動
│   ├── data/     JSON のパース・アセット管理・セーブ
│   └── audio/    BGM・SE
└── ui/         UI 層（game/ と config/ に依存）
```

依存の向きは `config ← 誰でも` / `game → config のみ` / `ui → game, config`。

**文言の型安全性について**: 文言は JSON に置いていますが、
`BattleStrings.attackLog(name, damage)` のようなメソッドの署名は Dart 側に残しています。
そのため呼び出し側の引数はコンパイラに検査されます。
JSON に書くのは本文のテンプレートだけです。

---

## 素材について

- **画像**（`assets/images/`）: すべて本プロジェクトで作成したものです。
- **音声**（`assets/audio/`）: 現状はすべて ffmpeg で生成したプレースホルダー音（サイン波）です。
  本番素材に差し替える場合は、同名のファイルを置き換えてください（BGM は `.mp3`、SE は `.wav`）。

---

## ARM64 Linux ホストでビルドする場合

Termux + proot など **aarch64 の Linux 上で Android ビルドをする場合のみ**、
追加の準備が必要です（通常の x86_64 の PC や macOS では不要です）。

Google が配布する `aapt2` が x86_64 専用のため、ARM64 ネイティブ版に差し替えます。

```bash
sdkmanager "build-tools;37.0.0"
```

ARM64 版の `aapt2` は、例えば GitHub の `Commit451/android-arm-build-tools` が配布しています。
**第三者のスクリプトをそのままシェルに流し込まず**、ダウンロードして中身を読んでから実行してください。

そのうえで、**リポジトリではなく `~/.gradle/gradle.properties`** に次を書きます。
（リポジトリ側に書くと、他の環境のビルドを壊します。）

```properties
android.aapt2FromMavenOverride=/path/to/android-sdk/build-tools/37.0.0/aapt2
```

なお NDK は不要です。`path_provider_android` を 2.2 系に固定して、
ネイティブビルドを要求する依存（`jni`）を外してあります（`pubspec.yaml` のコメント参照）。

---

## ライセンス

- **コード**: MIT License — [LICENSE](LICENSE)
- **画像・音声**（`assets/images/`・`assets/audio/`）: CC BY 4.0 — [LICENSE-ASSETS](LICENSE-ASSETS)

## 不具合の報告・要望

Issue で受け付けています。プルリクエストは受け付けていません。
