# HT_SEC_CHART CLONE Project Instructions

## 概要
- MT4 (MQL4, `#property strict`) 向けの秒足（デフォルト10秒足）サブウィンドウ表示インジケーター `Indicators/HT_Sec_Chart_Clone_Sub.mq4` と、EA連携（`GlobalVariable`）のプロジェクト。

## MQL4コーディング・描画の重要ルール
- `#property strict` 前提でコンパイルエラー・警告ゼロを目指す。
- `ObjectsTotal` はオーバーロード曖昧さを避けるため `ObjectsTotal(0, -1, -1)` を使用する。
- `OBJPROP_WINDOW_ID` はMQL4未定義のため使用せず、ウィンドウ番号判定には `ObjectFind(0, name)` または `ChartWindowFind` / `WindowFind` を使う。
- サブウィンドウのY軸スケール（実価格レンジ＆現在値）はインジケーターバッファ（`g_buf_hi` / `g_buf_lo` / `g_buf_cur`）で維持する。
- オブジェクト名にはチャートIDごとのプレフィックス（`g_pfx`）を付与し、`OnDeinit` で確実に削除する。

## EA連携（GlobalVariable）
- プレフィックス: `HTSEC_SYNC_<Symbol>_`
- 共有キー: `BID`, `STREAK`, `DIR`, `PIPS`, `TPS`, `BRK60`, `SCORE`, `BAR_SEC`, `UPDATED`
- `OnDeinit` 時は `InpEnableGVSync` 有効時に `HTSEC_SYNC_<Symbol>_*` のグローバル変数をクリーンアップする。