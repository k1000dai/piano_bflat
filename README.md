# piano_bflat

iOS鍵盤ピアノアプリ — 移調機能つき。
テナーサックス (B♭) やアルトサックス (E♭)、フレンチホルン (F) などの
プレイヤーが「読む音」(written pitch) で鍵盤を弾くと、コンサートピッチで
音が鳴ります。

## 機能

- 移調 7 種: C / B♭ / E♭ / F / A / D / G
- 2 オクターブ表示、`±` でオクターブシフト
- マルチタッチ対応 (和音)
- 軽量シンセ (AVAudioEngine + 加算合成サイン波 + ADSR)
- ノートラベル表示の ON/OFF

## ビルド

このリポジトリは Xcode プロジェクトファイル (`*.xcodeproj`) を含めず、
[XcodeGen](https://github.com/yonaskolb/XcodeGen) で `project.yml` から
生成する構成になっています。

```sh
brew install xcodegen
xcodegen generate
open PianoBflat.xcodeproj
```

その後 Xcode から実機 / シミュレータへ Run してください。

- 最低 iOS バージョン: 17.0
- 対応デバイス: iPhone / iPad (どちらも横向き推奨)

## 仕様メモ

「B♭ テナーサックスの C を弾くと B♭ が鳴る」=
画面上の鍵盤ラベルは「奏者が読む written pitch」、出力されるオーディオは
コンサートピッチ。`Transposition.swift` の `semitoneOffset` で実装。

| 楽器 | written→concert |
|------|-----------------|
| C    | 0   |
| B♭   | -2  |
| E♭   | -9  |
| F    | -7  |
| A    | -3  |
| D    | +2  |
| G    | -5  |

詳細は `docs/superpowers/specs/2026-05-26-piano-bflat-design.md` を参照。
