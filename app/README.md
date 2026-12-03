# インサイダー（Android アプリ）

1 台のスマホを回して遊ぶ、インサイダーゲームのアプリ。
クイズ本編を録音し、あらかじめ録っておいた点呼音声を手がかりに、バックエンドが話者付きで文字起こしする。
バックエンドとの契約は [`docs/api.md`](../docs/api.md)。

## 必要なもの

- Flutter 3.50 以降（Dart 3.14 以降）
- Android SDK（platform 36）と JDK 17 以降
- 実機かエミュレーター。マイクを使うので、実機のほうが確かめやすい

## 動かす

```sh
cd app
flutter pub get
flutter run
```

## APK を作る

```sh
cd app
flutter build apk --release
```

できあがる APK は `app/build/app/outputs/flutter-apk/app-release.apk`。
署名にはデバッグ用の鍵を使うので、ストアには出せないが、`adb install` や、APK ファイルを端末に送って直接入れる使い方はできる。

## バックエンドの URL

文字起こしの送信先は、ビルド時の `API_BASE_URL` で変えられる。
指定しないと `https://insider-backend-951161180207.asia-northeast1.run.app` に送る。

```sh
flutter run --dart-define=API_BASE_URL=https://example.com
flutter build apk --release --dart-define=API_BASE_URL=https://example.com
```

文字起こしの応答は最大 10 分待つ。

## テスト

```sh
cd app
flutter analyze
flutter test
```

## 構成

| 場所 | 中身 |
| --- | --- |
| `lib/game/models.dart` | 役職、設定、プレイヤー、フェーズ、`GameState`（ゲームマスターとインサイダーは `players` の添字で持つ） |
| `lib/game/transitions.dart` | ゲームの遷移（`GameState` を受けて返す純関数。Flutter に依存しない） |
| `lib/game/controller.dart` | `GameController`。画面が状態を変える唯一の入口 |
| `lib/game/transcript.dart` | 文字起こしの状態（読み込み中、成功、失敗、無音）と、そのプロバイダ（再試行つき） |
| `lib/services/` | `VoiceRecorder`（`record`）と `TranscriptionClient`（`http`）。テストでは差し替える |
| `lib/screens/` | フェーズごとの画面 |
| `lib/app.dart` | `phase` から画面を切り替えるルート。戻る操作は無効 |

## 補足

- 縦向き固定で、画面は常時点灯にしている。クイズ中に画面が消えると録音が止まるため。
- 役職の確認では、お題を見られるのはインサイダーだけ。庶民には「あなたは庶民です」だけを出す。
- 結果画面の「同じメンバーで次のゲーム」では、登録済みの名前と点呼音声をそのまま使う。ゲームマスターは登録順で次の人に移り（最後の人の次は最初の人）、インサイダーは選び直す。「メンバーを変える」は登録からやり直す。
- 録音中の最大音量（dBFS）を測り、-40 dBFS を下回ったら声が入っていないとみなす。点呼音声では警告を出すだけで先へ進める。クイズの録音は、バックエンドへ送らずに議論画面で「録音に声が入っていませんでした」と伝える。
