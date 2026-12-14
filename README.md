# ヘッドボードLED コントローラ（ESP32-S3）

ベッドのヘッドボードに付けた LED を、Home Assistant から操作するための ESP32 ファームウェアと、ブラウザ用の書き込み・設定ページです。

- 読書灯とバックライトの 2 系統を、PWM でそれぞれ独立に調光（0〜255、なめらかにフェード）
- MQTT で Home Assistant から操作。MQTT 自動探索（discovery）に対応しているので、接続すると自動で「ライト」が 2 つ追加される。ブローカーには TLS（MQTTS）でも接続できる
- 量産向けに、USB では設定を変えられない。Wi-Fi はスマホから Bluetooth で、MQTT・Tailscale・GPIO などは Wi-Fi に繋がった本体の設定ページ（`http://headboard-xxxxxx.local/`）で設定する
- 本体の設定ページでは、動作ログ・前回の再起動の理由と直前のエラーも見られ、ファームウェアの更新（OTA）もできる。更新に失敗したら前の版に自動で戻る
- 最初のファームウェアの書き込みは、USB で繋いだパソコンのブラウザから行う（ESP Web Tools を同梱）
- 基板上のフルカラー LED で、Wi-Fi・Tailscale・MQTT の接続状態を色で表示。OLED ディスプレイ（SSD1306、128×64）をつなげば、文字でも表示（Seeed Studio XIAO ESP32S3 版は OLED で表示）
- Home Assistant から本体の状態（電波の強さ・再起動の理由・エラー・メモリ・温度など）と、ライトの点灯時間・消費電力・電力量を見られる。再起動やファームウェアの更新も Home Assistant から行える
- ESP32 自身が Tailscale で tailnet に参加し、離れた場所の Home Assistant の MQTT ブローカーにも VPN 経由で接続できる（[MicroLink](https://github.com/CamM2325/microlink) を組み込み）

## ファイル構成

| パス | 内容 |
|---|---|
| `main/` | ファームウェアのソース（ESP-IDF / C） |
| `main/Kconfig.projbuild` | ビルド時の設定（ボード、開発用に USB から設定できるようにするか、Home Assistant からの更新に使う配布元の URL） |
| `main/board.h` | ボードごとの違い（GPIO の既定値、配布するファイル名など） |
| `main/status_led.c`、`main/status_oled.c` | 状態表示（N16R8 のフルカラー LED、OLED）。表示する状態の判定は `main/status.c` で共通 |
| `main/oled_font.c` | OLED 用のフォント（X11 misc-fixed、パブリックドメイン。`tools/gen_font.py` で作る） |
| `components/mdns/` | mDNS（Espressif、Apache-2.0、mdns-v1.15.1 を同梱。`headboard-xxxxxx.local` の名前で本体を開くため） |
| `partitions.csv` | フラッシュの区画（N16R8 用。ファームウェア 4MB × 2 の OTA 構成と、クラッシュの記録 256KB） |
| `partitions_8mb.csv` | フラッシュ 8MB 用の区画（XIAO 用。ファームウェア 3.75MB × 2 と、クラッシュの記録 256KB） |
| `components/microlink/` | Tailscale クライアント MicroLink（MIT、コミット 1cb8d1c を同梱。中継（DERP）の地域が違う相手に送る変更あり、`VERSION` 参照） |
| `sdkconfig.defaults*` | ビルド設定（共通 / ESP32-S3 用 / ボードごと（`.n16r8`、`.xiao`）） |
| `keys/headboard-signing-pubkey.pem` | ファームウェアの署名を確かめる公開鍵（秘密鍵はリポジトリに入れない。「ファームウェアの署名」参照） |
| `web/index.html` | 書き込み・設定ページ。本体にも組み込まれ、本体の設定ページとしても使われる |
| `web/firmware/headboard-led-ota.bin` | ビルド済みファームウェア（ESP32-S3 用のアプリ。USB での書き込みと、本体の設定ページからの更新の両方に使う） |
| `web/firmware/headboard-led-boot.bin`, `headboard-led-otadata.bin` | USB で書き込むときに一緒に書き込むブートローダーとパーティション表、起動するアプリの選択（設定の保存領域には書き込まない） |
| `web/manifest.json` | ESP Web Tools 用の定義 |
| `web/xiao/` | XIAO ESP32S3 用の `manifest.json` と `firmware/headboard-led-xiao-*.bin`（ファイルの役割は N16R8 用と同じ） |
| `web/vendor/esp-web-tools/` | ESP Web Tools 10.4.0（Apache-2.0）。CDN に頼らずオフラインでも動くよう同梱 |
| `web/vendor/qrcode-generator/` | QR Code Generator 2.0.4（MIT）。本体ラベルの QR コード用 |
| `tools/serve.py` | 設定ページをローカルで開くための簡易サーバー |
| `.devcontainer/` | VS Code の devcontainer 設定（ESP-IDF v5.3.1 のイメージを使用） |
| `tools/build.sh` | ESP-IDF 環境でビルド・署名して `web/` を更新（docker は使わない。署名用の秘密鍵が必要） |
| `tools/package_web.py` | ビルド結果を `web/firmware/`（XIAO 用は `web/xiao/firmware/`）にまとめ、ライセンス表示を `web/` にコピーする |
| `tools/gen_font.py` | OLED 用のフォントを BDF から C の配列にする |
| `.github/workflows/pages.yml` | GitHub に置いた場合に、`web/` を GitHub Pages に公開する設定（ビルドはせず、ファームウェアの署名を確かめてから公開）。公開したあと、新しい版のタグとリリースを作る |
| `CHANGES.md` | 版ごとの短い要約。ビルドのときに `manifest.json` の `release_summary` に入り、Home Assistant の更新の画面に表示される |
| `tools/release.sh` | `web/manifest.json` の新しい版にタグ `v<版>` と GitHub のリリースを作る（`pages.yml` から呼ぶ。`--dry-run` で本文を確かめられる） |
| `platformio.ini` | PlatformIO でビルドする場合の設定 |
| `LICENSE` | このプロジェクトのライセンス（MIT） |
| `THIRD_PARTY_NOTICES.md` | 同梱・組み込みしている第三者のソフトウェアのライセンス |
| `web/LICENSE.txt`、`web/THIRD_PARTY_NOTICES.txt` | 上の 2 つのコピー（設定ページからリンク。`tools/package_web.py` が作成） |

## 基板と配線（既定値）

次の 2 種類のボードに対応しています。ファームウェアはボードごとに別です（書き込みページでボードを選びます）。

- ESP32-S3-DevKitC-1 互換の ESP32-S3 N16R8 基板（フラッシュ 16MB、オクタル PSRAM 8MB）。状態表示は基板上のフルカラー LED
- Seeed Studio XIAO ESP32S3（フラッシュ 8MB、オクタル PSRAM 8MB）。状態表示は、つないだ OLED ディスプレイ（SSD1306、128×64、I2C）。フラッシュ 16MB の XIAO ESP32S3 Plus でも、XIAO 用のファームウェアが動きます（8MB だけを使います）

### ESP32-S3 N16R8

| 用途 | 既定の GPIO |
|---|---|
| 読書灯 | GPIO4 |
| バックライト | GPIO5 |
| 状態表示 LED（基板上の WS2812） | GPIO48 |
| OLED の SDA・SCL（任意） | 使わない（つなぐときの例: GPIO8・GPIO9） |

OLED ディスプレイ（SSD1306）もつなげます。3.3V・GND・SCL・SDA の 4 本でつなぎ、設定ページの「状態表示」で SDA と SCL の GPIO を入れて保存します。フルカラー LED と OLED の両方に表示します（表示の内容は「[状態表示（OLED）](#状態表示oled)」）。起動時の動作に関わる GPIO0・3・45・46 と、使用中の GPIO48・4・5 は避けてください。

GPIO は設定ページから変更できます。フラッシュと PSRAM が使う GPIO26〜37、USB 端子の GPIO19・20、COM 端子の GPIO43・44 は選べません。
ESP32 のピンで LED を直接駆動することはできないので、ロジックレベル N チャネル MOSFET などのドライバを挟んでください。ドライバがアクティブ Low の回路なら、設定ページの「出力を反転する」をオンにします。PWM 周波数の既定は 5 kHz（13 bit 分解能。周波数を下げると最大 14 bit）です。

明るさ（1〜255）は、設定ページの「最小デューティ比」（明るさ 1）から「最大デューティ比」（明るさ 255）までを対数で割り振ります。1 段ごとに同じ割合で明るくなるので、目で見た変化がほぼ均等になります（照明の調光規格 DALI と同じ考え方。既定の 0.1〜100% では 1 段で約 2.8%、明るさ 50% で約 3%）。暗いときにちらつくなら最小を上げ、明るい側で変化がなくなるなら最大を下げて、回路に合わせてください。

LED 電球などに入っている定電流ドライバ（入力に電解コンデンサとコイルがある小さな基板）を、電源ごと PWM でオン・オフするつなぎ方は、調光に向きません。コンデンサで平らにされて明るい側で変化がなくなり、暗い側ではドライバが止まったり動いたりしてちらつきます。LED に直列に電流制限の抵抗を入れて MOSFET で駆動するか、PWM 調光の入力（DIM 端子）があるドライバを使ってください。

基板の USB-C 端子は 2 つとも使えます。

- **COM 端子**（USB シリアル変換チップ経由）: 書き込み・状態表示・ラベル表示ができ、動作ログも出ます
- **USB 端子**（ESP32-S3 内蔵の USB）: 書き込み・状態表示・ラベル表示ができます。ログは出ません

基板の BOOT ボタン（GPIO0）は、動作中に長押しすると次のように働きます。

| 押す長さ | 動作 | 状態表示 LED |
|---|---|---|
| 3 秒以上 | Wi-Fi の設定だけを消して再起動し、Bluetooth での設定を待つ（MQTT などの設定は残る）。「Tailscale からだけ受け付ける」もオフに戻す | 白・点灯 |
| 10 秒以上 | すべての設定と累計（点灯時間・起動回数など）を消して再起動（工場出荷時の状態） | 赤・点灯 |

LED の色が変わったところで離すと、その動作をします。短く押すと、消えている状態表示を 10 秒間出し直します。

### Seeed Studio XIAO ESP32S3

| 用途 | 既定の GPIO（XIAO のピン） |
|---|---|
| 読書灯（LED1） | GPIO9（D10） |
| バックライト（LED2・LED3） | GPIO44（D7） |
| OLED の SDA | GPIO5（D4） |
| OLED の SCL | GPIO6（D5） |

- OLED は 3.3V・GND・SCL・SDA の 4 本でつなぎます（I2C のアドレスは 0x3C か 0x3D を自動で探します）。OLED の GPIO は、設定ページで変えられます（両方 -1 で使わない）
- 既定の GPIO は専用基板（`物理実装/JLCPCB/`）の配線に合わせています。2.7.1〜2.9.0 の既定値（読書灯 GPIO7、OLED GPIO8・9）は専用基板と合っていません。それらの版で設定した本体は、設定ページで読書灯 9、OLED の SDA 5・SCL 6 に直してください（保存済みの設定は更新しても引き継がれるため）
- XIAO の USB-C 端子は ESP32-S3 内蔵の USB です。書き込み・状態表示・ラベル表示ができます。ログは D6（GPIO43、TX）に出るので、見るときは USB シリアル変換器をつないでください（設定ページのログ欄は、本体の設定ページなら Wi-Fi 経由で見られます）
- D7（GPIO44）は COM 端子の RX ですが、XIAO ではバックライトに使うので、COM 端子からの設定の入力は受け付けません（設定は USB-C 端子から）
- D6（GPIO43）はログ用なので選べません。D2（GPIO3）は起動時の動作を決めるピンなので、ライトには使わないでください
- BOOT ボタン（B）の働きは N16R8 と同じです。押している間は、画面に離したときの動作と、押している秒数が出ます
- 基板上のオレンジの LED（GPIO21）は使いません

## 状態表示 LED

| 状態 | 色と光り方 |
|---|---|
| Wi-Fi 未設定（Bluetooth での設定待ち） | 紫・ゆっくり点滅 |
| Wi-Fi 接続中・切断 | 青・速い点滅 |
| Tailscale 接続中（Tailscale を使う場合） | 水色・点滅 |
| MQTT 接続待ち・切断、ブローカー未設定 | 黄・点滅 |
| Tailscale の認証失敗、MQTT の接続拒否（ユーザー名・パスワード違い） | 赤・点滅 |
| すべて正常 | 緑・点灯 → 10 秒後に消灯 |
| Home Assistant からの操作を受信 | 緑・一瞬点滅 |

- 起動直後に白が一瞬点灯します（LED の点灯確認）
- 問題が複数あるときは、Wi-Fi → Tailscale → MQTT の順に、先にある問題を表示します
- 明るさ（既定 32/255）、GPIO（-1 で使わない）、正常時も点灯し続けるかは、設定ページの「状態表示 LED」で変えられます。いま表示している状態は「動作確認」欄にも出ます
- 互換基板には、LED の横に「RGB」と書かれたはんだジャンパがあり、そこをはんだで繋がないと点灯しない製品があります。点灯しないときは確認してください

## 状態表示（OLED）

XIAO ESP32S3 では標準の表示です。N16R8 では、つないで設定したときだけ表示します（フルカラー LED と両方に表示）。

上段（16 ドット）にホスト名と接続状態のアイコン、下段に 1 行 16 文字 × 3 行で状態を英語で表示します。上段の高さを 16 ドットにしているので、上が黄色・下が青の 2 色のモジュールでも、区切りが合います。

```
headboard-a1b2c3  ▂▄▆ [TS][MQ]     ← Wi-Fi の電波の強さ、Tailscale、MQTT
Reading   ON  80%
Backlight OFF
192.168.1.23                        ← Tailscale を使っていれば、tailnet の IP と 3 秒ごとに交互
```

| 状態 | 表示 |
|---|---|
| 起動直後（1 秒） | `Headboard LED`、版、`XIAO ESP32S3` |
| Bluetooth での設定待ち | `Wi-Fi not set` / `Setup via BLE:` / 本体の名前（`PROV_HB_xxxxxx`）。設定用コードは表示しません |
| Wi-Fi 接続中・切断 | `Wi-Fi` / `Connecting...` / SSID |
| Tailscale の認証失敗 | `Tailscale` / `Auth failed (!)` / `Check auth key` |
| Tailscale 接続中 | `Tailscale` / `Connecting...` |
| MQTT の接続拒否 | `MQTT` / `Refused (!)` / `Check user/pass` |
| ブローカー未設定 | `MQTT` / `Not configured` / `Open web setup` |
| MQTT 接続中・切断 | `MQTT` / `Connecting...` / ブローカーのホスト名 |
| すべて正常 | ライトの状態と IP アドレス → 10 秒後に画面を消す |
| BOOT ボタンを押している | `3s: Reset Wi-Fi` / `10s: Reset all` と進み具合 → 3 秒で `Release to: Reset Wi-Fi` → 10 秒で画面全体を反転して `Release to: RESET ALL` |
| 本体を光らせる（Home Assistant） | 画面全体を速く点滅し、`HERE` を大きく表示（10 秒） |

- 上段のアイコンは、繋がっていれば塗りつぶし、接続中は枠だけ、エラーは斜線入りです。Tailscale を使わないときは TS を出しません。下段に tailnet の IP を出している間は、TS の下に線が出ます
- 画面が消えているときも、Home Assistant からライトを操作すると 5 秒（操作したライトの行を 1 秒反転）、BOOT ボタンを短く押すと 10 秒表示します。問題があるときは、消さずに表示し続けます
- 明るさ（既定 32/255）と、正常なときも表示し続けるか、表示を 180° 回すかは、設定ページの「状態表示」で変えられます。明るさは Home Assistant からも変えられ、すぐに反映されます。明るさが 32 未満のときは、OLED の駆動の設定（プリチャージ期間と VCOMH の電圧）を段階的に下げて、さらに暗くします
- 焼き付きを防ぐため、表示を 1 分ごとに 0〜2 ドット横にずらします

## 使い方

量産時の流れは次のとおりです。USB を使うのは 1 の書き込みとラベルの印刷だけで、設定はすべて無線で行います。

1. 未設定のファームウェアを USB で書き込み、本体のラベル（QR コードと設定用コード）を印刷して貼る
2. スマホのアプリ「ESP BLE Provisioning」で QR コードを読み、Wi-Fi を設定する
3. 同じネットワークのパソコンかスマホで本体の設定ページを開き、MQTT などを設定する

### 1. ファームウェアを書き込む（USB）

Web Serial は HTTPS か localhost でしか動かないため、HTML ファイルを直接開かずに、次のどちらかで書き込み用のページを開きます。

- devcontainer の中で `python tools/serve.py` を実行し（8000 番は自動で転送されます）、ホストの Chrome か Edge で http://localhost:8000 を開く
- GitHub のリポジトリに置き、GitHub Pages を有効にする（`.github/workflows/pages.yml` が `web/` を自動で公開します）

基板を USB で繋ぎ、ボード（ESP32-S3 N16R8 か Seeed Studio XIAO ESP32S3）を選んでから「ESP32 に書き込む」を押してシリアルポートを選びます。初回は「消去」を選んでください。
ボードを間違えて N16R8 用を XIAO に書き込むと、「ESP32 に接続」したときに警告が出ます（フラッシュの大きさで判断します）。
COM 端子でポートが表示されないときは、USB シリアル変換チップ（CH340 / CH343 / CP210x）のドライバを入れてください。書き込みが始まらないときは、BOOT ボタンを押したまま RST ボタンを押して離し、書き込みモードにしてから試してください。

2.4.0 からは、USB で書き込んでも設定は消えません（「消去」を選んだときだけ消えます）。2.3.0 までは、USB で書き込むと「消去」を選ばなくても設定が消えていました。

**2.0.0 より前の版から上げるとき:** フラッシュの区画を OTA 用に変えたため、一度だけ USB で「消去」を選んで書き込んでください。それまでの設定は消えるので、設定し直しが必要です。2.0.0 以降は、本体の設定ページから更新できます。

### 2. ラベルを印刷する（USB）

書き込み画面を閉じてから「ESP32 に接続」を押すと、本体の名前（`PROV_HB_xxxxxx`）、設定用コード（8 文字）、本体の設定ページのアドレスと、アプリ用の QR コードが表示されます。「ラベルを印刷」で、この部分だけを印刷できます。

- 設定用コードは本体ごとに決まっていて（チップ固有の ID から作る）、Bluetooth での設定と本体の設定ページのログインに使います。他の人に見せないでください
- ごくまれに固有 ID の無いチップがあり、その場合は初回の起動時に乱数でコードを作って保存します。この場合だけは、工場出荷時に戻してもコードは変わりませんが、フラッシュを消去して書き込むとコードが変わるので、ラベルを貼り直してください
- 量産版のファームウェアは USB から設定を変えられないため、USB の画面には設定の欄が出ません（「状態」「ログ」「点灯テスト」は使えます）

### 3. Wi-Fi を設定する（Bluetooth）

1. スマホに Espressif の公式アプリ「ESP BLE Provisioning」（iOS / Android）を入れます
2. 本体の電源を入れ、状態表示 LED が紫でゆっくり点滅していることを確かめます（Bluetooth での設定待ち）
3. アプリで「Provision New Device」を選び、ラベルの QR コードを読みます。QR が使えないときは、手動で本体の名前（`PROV_HB_xxxxxx`）を選び、設定用コードを入れます
4. 一覧から Wi-Fi を選び、パスワードを入れます。繋がると設定が保存され、Bluetooth は止まります

パスワードの誤りなどで繋がらないときは、アプリにその旨が表示され、そのまま入れ直せます。Wi-Fi を変えたいときは、BOOT ボタンを 3 秒以上押してください。

### 4. 本体の設定ページで設定する（Wi-Fi）

本体と同じネットワークのパソコンかスマホのブラウザで `http://headboard-xxxxxx.local/` を開き（`xxxxxx` はラベルに書かれています）、設定用コードでログインします。`.local` の名前で開けないとき（一部の Android など）は、ルーターの管理画面で本体の IP アドレスを調べて `http://<IP アドレス>/` で開いてください。

MQTT ブローカー（Home Assistant の Mosquitto アドオンなど）のアドレス・ユーザー名・パスワードなどを入力して「保存して再起動」を押します。
パスワード欄は、空欄のまま保存すると以前の値が残ります。「動作確認」のスライダーで、その場で明るさを変えられます。

#### MQTT を TLS で接続する（任意）

ブローカーが TLS（MQTTS、通常は 8883 番）に対応していれば、「MQTT」欄の「TLS で接続する」をオンにします（ポートが 1883 なら 8883 に変わります）。

- ブローカーの証明書を自分で作った（自前の CA で署名した）場合は、「CA 証明書」に CA の証明書（`ca.crt` など、`-----BEGIN CERTIFICATE-----` で始まるもの）の中身を貼り付けます。空欄なら、公開の認証局（Let's Encrypt など）の証明書として確かめます
- 「ブローカーのホスト名 / IP」は、ブローカーの証明書に入っている名前か IP アドレス（subjectAltName）のどれかと同じにしてください。違うと接続しません
- 本体は時計を持たないので、証明書の有効期限は確かめません（期限が切れても繋がります）。期限の前に作り直してください
- Tailscale 経由の接続はもともと暗号化されていますが、TLS をオンにすれば、その場合も同じように証明書を確かめます

- この設定ページは暗号化していない HTTP です。家庭内の LAN で使う前提です（Tailscale 経由で開けば、経路は暗号化されます。Tailscale からだけ開けるようにもできます。「5. Tailscale を使う」参照）
- 設定用コードを 5 回続けて間違えると、1 分間ログインできなくなります

#### ファームウェアの更新（OTA）

本体の設定ページの「ファームウェアの更新」で `web/firmware/headboard-led-ota.bin`（XIAO は `web/xiao/firmware/headboard-led-xiao-ota.bin`）を選んで「更新する」を押します。書き込みが終わると再起動します。

- 新しいファームウェアが起動して Wi-Fi に繋がるまで（Wi-Fi 未設定なら起動するまで）に失敗すると、次の起動で前の版に自動で戻ります
- `headboard-led-boot.bin` などの USB 用のファイルや ESP32-S3 用でないファイル、別のボード用のファイルは、書き込む前に断ります（ボードごとにプロジェクト名を変えて見分けています。2.5.0 以前の N16R8 も、XIAO 用は断ります）
- 2.3.0 からは、正しい鍵で署名したファームウェアだけを書き込みます（Home Assistant からの更新も同じ）。署名がないものや違う鍵のものは、書き込みの最後で断り、今の版のまま動き続けます。2.2.0 以前から 2.3.0 への更新は、まだ署名を確かめない版からなので、そのまま入ります

Home Assistant の「設定 → 更新」からも更新できます（下の「6. Home Assistant で確認する」）。

#### 開発用に USB から設定できるようにする

開発中は、`idf.py menuconfig` の「ヘッドボードLED → USB から設定を変更できるようにする（開発用）」をオンにしてビルドすると、以前の版と同じように USB の設定ページから Wi-Fi・MQTT などを設定できます。量産用のファームウェアでは必ずオフ（既定）にしてください。

### ログの見方と MQTT に繋がらないとき

本体の設定ページ（USB の設定ページでも同じ）の「動作確認」欄は自動で更新され、MQTT に繋がっていないときは、その理由が赤字で表示されます。起動してからの時間、前回の再起動の理由（電源投入・クラッシュ・ウォッチドッグなど）、空きメモリ（内蔵 RAM の今と起動してからの最小値、PSRAM）、直近のエラーと、前回の起動中の最後のエラーも表示されます。

前回の起動がクラッシュで終わったときは、「前回のクラッシュ」にクラッシュの理由・タスク・Backtrace（アドレスの並び）が赤字で表示されます。クラッシュの記録をフラッシュに残しておき、次の起動で読み出すので、シリアルを繋いでいなくても分かります。アドレスは、同じ版をビルドした `build/headboard_led.elf` で関数と行に変換できます（`xtensa-esp32s3-elf-addr2line -pfiaC -e build/headboard_led.elf <アドレス…>`）。

- クラッシュの記録の区画は 2.4.0 で追加しました。2.3.0 以前から本体の設定ページ（Wi-Fi）で更新した本体には区画がないので、一度 USB で書き込んでください（2.4.0 の書き込みページからなら設定は消えません）

| 表示 | 主な原因 |
|---|---|
| 接続を拒否されました: ユーザー名かパスワードが違います / 認証されませんでした | MQTT のユーザー名・パスワード（Home Assistant の Mosquitto アドオンなら、HA のユーザーか、アドオン設定の logins） |
| 接続を断られました / 接続が切られました | ポート番号の誤り（通常は 1883、TLS なら 8883）、ブローカーが動いていない |
| TLS で接続できません | TLS 用でないポート（1883 など）に TLS で繋ごうとしている |
| ブローカーの証明書に「…」が入っていません | ブローカーのホスト名 / IP が、証明書に入っている名前・IP と違う |
| ブローカーの証明書が、設定した CA 証明書で確かめられません | 貼り付けた CA 証明書が、ブローカーの証明書に署名した CA のものでない |
| 応答がありません | IP アドレスの誤り、ファイアウォール、別のネットワーク |
| ホスト名を IP アドレスに変換できません | `homeassistant.local` のような名前は使えないことがあります。IP アドレスで指定してください |
| Tailscale の接続を待っています | Tailscale がオンで、ブローカーにホスト名か tailnet のアドレス（100.64〜100.127）を指定していて、Tailscale がまだ繋がっていない |

ログ欄には次の機能があります。本体の設定ページでは、本体が貯めている起動してからのログ（最大 64KB）を、Wi-Fi 経由でいつでも見られます。USB では COM 端子で接続したときだけ表示されます。前回の起動の最後のログ（2KB、クラッシュの直前など）は「[前回]」を付けて最初に表示します。電源を切ると前回のログは消えます。

- 「一時停止」: 表示を止めます（受信は続き、「再開」でまとめて表示）。ログ欄を上にスクロールしても止まります
- 「直近500行をコピー」: 絞り込み後の最新 500 行をクリップボードにコピーします
- 「ファイルに保存」: 受信した全ログ（最大 20,000 行）をテキストファイルに保存します
- 絞り込み欄（例: `mqtt`、`broker:`）と「警告とエラーだけ」。エラーは赤、警告は黄で表示されます

Tailscale の途中経過のログは、通常は警告以上だけにしています。調べたいときは「デバイス」欄の「詳細ログを出す」をオンにして保存してください。

### 5. Tailscale を使う（任意）

1. Tailscale の管理画面（Settings → Keys）で認証キーを作ります。ESP32 を置きっぱなしにするなら「Reusable」はオフ、期限切れで外れないよう登録後にデバイスの「Disable key expiry」をオンにしておくと安心です
2. 本体の設定ページの「Tailscale」で「tailnet に接続する」をオンにし、認証キーと tailnet 上のホスト名（既定は `headboard-xxxxxx`）を入れて保存します
3. MQTT ブローカーのホスト名に、Home Assistant の tailnet 上の名前（例: `homeassistant`）か tailnet のアドレス（`100.64.x.x`〜`100.127.x.x`）を入れると、Tailscale 経由で接続します。LAN の IP アドレスを入れた場合は、Tailscale の接続を待たずに LAN で直接繋ぎます。`homeassistant.local` のような LAN のホスト名も、Tailscale がオンのときは Tailscale の接続を待ってから繋ぎます（tailnet 上に同じ名前が無ければ、通常の DNS で探します）

「動作確認」欄に Tailscale の状態と VPN の IP アドレスが表示されます。認証キーかホスト名を変えると、次の起動時に鍵を作り直して登録し直します。

#### 本体の設定ページを Tailscale からだけ開けるようにする（任意）

「Tailscale」欄の「本体の設定ページと更新を Tailscale からだけ受け付ける」をオンにすると、LAN から本体の設定ページ・WebSocket・ファームウェアの更新に繋いでも断ります（「Tailscale からだけ開けます」と表示）。設定用コードが漏れても、LAN 内からは設定も更新もできなくなります。

- 先に、Tailscale で `http://<tailnet 上のホスト名>/` を開けることを確かめてからオンにしてください（オンにするときに確認が出ます）
- Tailscale の ACL で、本体に繋げる端末を自分の端末と Home Assistant に絞っておくと、さらに安全です
- tailnet から本体の tailnet の IP に繋いできた接続だけを受け付けます。接続元のアドレスだけでは判断しないので、LAN から接続元を偽っても開けません。2.4.1 からの動作です
- Tailscale に繋がらなくなると、本体の設定ページは開けません（ライト・MQTT・Home Assistant からの更新はそのまま動きます）。戻すには、BOOT ボタンを 3 秒押して Wi-Fi の設定を消し、Bluetooth で設定し直します。これで LAN からも開けるようになります
- Home Assistant のデバイスのページの「デバイスを設定」のリンクは、いつも `http://headboard-xxxxxx.local/`（LAN）を指すので、オンのときは「Tailscale からだけ開けます」と表示されます。Tailscale の `http://<tailnet 上のホスト名>/` から開いてください
- Home Assistant からの更新（GitHub Pages から本体が取りに行く）と、MQTT の接続には関係しません。MQTT も Tailscale 経由にしたいときは、ブローカーに tailnet の端末名か Tailscale Services のサービス名（例: `homeassistant`）、またはアドレスを指定します。サービス名は、制御サーバーが配る DNS の追加の記録（ExtraRecords）から引き、サービスの VIP へはサービスを出している端末を通して送ります（2.11.0 から）

### 6. Home Assistant で確認する

Home Assistant に MQTT 統合が設定されていれば、「設定 → デバイスとサービス → MQTT」に、設定ページで付けた名前のデバイスが現れ、「読書灯」と「バックライト」の 2 つのライトが追加されます。明るさとフェード時間（transition）を指定できます。

デバイスのページには、ライトのほかに次のエンティティが追加されます。診断と操作の項目は、デバイスのページの「診断」「設定」欄にまとまり、普段のダッシュボードには出ません。

| 種類 | エンティティ |
|---|---|
| ライトの累計 | 読書灯・バックライトそれぞれの点灯時間、点灯回数、消費電力（推定）、電力量（推定） |
| 診断 | Wi-Fi の電波の強さ・SSID・アクセスポイント・チャンネル、IP アドレス、稼働時間、前回の再起動の理由、前回の再起動が異常か（電圧低下・クラッシュ・ウォッチドッグ）、直前のエラー、前回の起動の最後のエラー、空きメモリ（今と最小値）、内蔵 RAM の空き（今と最小値）、PSRAM の空き、チップの温度、状態表示 LED の表示、起動した回数、電圧低下による再起動の回数、クラッシュによる再起動の回数、Wi-Fi が切れた回数、MQTT の再接続の回数 |
| 診断（Tailscale を使うときだけ） | Tailscale の状態・IP アドレス・ピアの数・認証エラー |
| 操作 | 再起動、本体を光らせる（状態表示 LED が白で 10 秒速く点滅。XIAO は画面が点滅）、更新を確認（配布元の新しい版をすぐに確かめる。配布元を設定したときだけ）、累計をクリア（設定は残る。誤操作を避けるため最初は無効で、使うときはデバイスのページで有効にする）、状態表示 LED の明るさ、状態表示 LED を常に点灯、詳細ログ（XIAO では「画面の明るさ」「画面を常に表示」） |
| 更新 | ファームウェア（新しい版があると「設定 → 更新」に出て、そこから書き込める） |

- 値は 60 秒ごと（と、操作したとき・MQTT に繋がったとき）に送ります
- 消費電力と電力量は、本体の設定ページの「定格消費電力」（既定 1 W）× PWM のデューティ比から計算した推定値です。電力量は Home Assistant の「エネルギー」ダッシュボードに個別のデバイスとして追加できます
- 点灯時間・点灯回数・電力量・起動回数などの累計は、本体に 10 分ごと（と意図した再起動の前）に保存し、再起動しても続きから数えます。電源を急に切ると、最後の保存から後の分（最大 10 分）は残りません
- 累計は工場出荷時に戻すか、設定ページか Home Assistant の「累計をクリア」で 0 に戻ります（「累計をクリア」では設定は残ります）。量産時の検査で増えた分は、出荷前に消してください
- Wi-Fi が切れた回数と MQTT の再接続の回数は、起動してからの回数です（Home Assistant の履歴で長期の傾向を見られます）
- 新しい版は、本体が MQTT につないだときと 6 時間ごと（と HA の「更新を確認」ボタンを押したとき）に配布元（既定は `https://yamadamasanori.github.io/headboard/`、XIAO は `https://yamadamasanori.github.io/headboard/xiao/`。`idf.py menuconfig` の「ヘッドボードLED → ファームウェアの配布元」で変更、空にすると使わない）の `manifest.json` を見て探します。HTTPS でサーバーの証明書を確かめてから取得します。GitHub に push してから Pages に公開され、キャッシュが切れるまで 10 分ほどかかります
- 設定用コード・パスワード・Tailscale の認証キーは MQTT に送りません

## MQTT の仕様

`<id>` は MAC アドレスから作る固有 ID（例: `headboard_a1b2c3`）で、設定ページに表示されます。

| トピック | 向き | 内容 |
|---|---|---|
| `homeassistant/light/<id>/reading/config` など | ESP32 → HA | 自動探索の設定（retain） |
| `headboard/<id>/status` | ESP32 → HA | `online` / `offline`（LWT、retain） |
| `headboard/<id>/reading/set`、`.../backlight/set` | HA → ESP32 | `{"state":"ON","brightness":128,"transition":2}`。`ON` / `OFF` だけでも可 |
| `headboard/<id>/reading/state`、`.../backlight/state` | ESP32 → HA | `{"state":"ON","brightness":128,"color_mode":"brightness"}`（retain） |
| `homeassistant/<sensor など>/<id>/<key>/config` | ESP32 → HA | 診断・累計・操作・更新のエンティティの自動探索の設定（retain）。使わなくなったもの（Tailscale をオフにしたときなど）は空のメッセージで消す |
| `headboard/<id>/diag` | ESP32 → HA | 診断と累計をまとめた JSON（60 秒ごと、retain）。各エンティティは `value_template` でここから値を取り出す |
| `headboard/<id>/update` | ESP32 → HA | `{"installed_version":"2.1.1","latest_version":"2.1.2","release_url":"https://github.com/yamadamasanori/headboard/releases/tag/v2.1.2","release_summary":"- ...","in_progress":false,"update_percentage":null}`（retain）。`release_url` は HA の「リリースのお知らせを読む」のリンク、`release_summary` は更新の画面に出す最新の版の要約（配布元の `manifest.json` から。なければ `null`） |
| `headboard/<id>/restart/set`、`.../identify/set`、`.../check_update/set`、`.../reset_usage/set` | HA → ESP32 | ボタン（内容は何でもよい）。retain 付きのものは無視する |
| `headboard/<id>/sled_brightness/set` | HA → ESP32 | `1`〜`255` |
| `headboard/<id>/sled_always_on/set`、`.../log_verbose/set` | HA → ESP32 | `ON` / `OFF`（本体に保存し、すぐに反映） |
| `headboard/<id>/update/set` | HA → ESP32 | `install` で配布元の新しい版を書き込んで再起動。retain 付きのものは無視する |

ボタンと更新のコマンドは、ブローカーに保持（retain）されていると繋ぐたびに届き、再起動や更新を繰り返してしまうので、retain 付きのものは無視します（ログに `ignored retained command` と出ます）。

Home Assistant が再起動したとき（`homeassistant/status` に `online`）は、自動探索の設定を送り直します。電源投入時はどちらも消灯から始まります。

## 設定コマンド（USB シリアルと WebSocket）

設定ページは、115200 bps のシリアル（USB）か、本体の `ws://headboard-xxxxxx.local/ws`（Wi-Fi）で、1 行 1 コマンドの JSON を送っています。応答は `@@` で始まる 1 行の JSON です（それ以外の行はログ）。WebSocket では最初に `{"cmd":"login","pop":"<設定用コード>"}` でログインします。

```
{"cmd":"hello"}                      機種・バージョン・本体の名前（USB では設定用コードも）
{"cmd":"get"}                        現在の設定（パスワードは「設定済みか」だけ）
{"cmd":"set","config":{...},"reboot":true}   設定を保存（含めた項目だけ変更）
{"cmd":"status"}                     Wi-Fi / MQTT / Tailscale / ライト / 状態表示 LED の状態、空きメモリ（合計・内蔵 RAM の今と最小値・PSRAM）、再起動の理由、エラー、前回のクラッシュ
{"cmd":"prev_log"}                   前回の起動の最後のログ
{"cmd":"light","id":"reading","brightness":100}   点灯テスト
{"cmd":"reset_usage"}                累計（起動回数・点灯時間・電力量など）を 0 に戻す（設定は残す）
{"cmd":"reboot"} / {"cmd":"factory_reset"}
```

量産版（開発用の設定がオフ）では、USB から使えるのは `hello`・`status`・`light`・`prev_log` だけです。

## ビルド

VS Code で「Reopen in Container」を選び、コンテナの中で次を実行します。ESP-IDF v5.3.1 と Python はイメージに入っているので、ホストに ESP-IDF や Python は不要です。docker コマンドは使いません。

```sh
sh tools/build.sh
```

N16R8 用と XIAO 用の両方をビルドし、`web/firmware/`（アプリの `headboard-led-ota.bin` と、USB 用の `headboard-led-boot.bin`・`headboard-led-otadata.bin`）と `web/manifest.json`、`web/xiao/`（同じく `headboard-led-xiao-*.bin` と `manifest.json`）も更新されます。署名用の秘密鍵（`secrets/headboard-signing-key.pem`）がないとビルドできません。`build.sh` は `idf.py set-target` で `sdkconfig`（XIAO は `sdkconfig.xiao`）を作り直すので、`menuconfig` で開発用の設定をオンにしたときは、`build.sh` ではなく次のように実行してください。

```sh
idf.py build && python tools/package_web.py                                    # N16R8
idf.py -B build-xiao -DHB_BOARD=xiao build && python tools/package_web.py build-xiao   # XIAO
```

ボードは `-DHB_BOARD`（既定は `n16r8`）で選びます。ボードごとに `sdkconfig` とビルドのディレクトリを分けてください（XIAO は `sdkconfig.xiao` と `build-xiao`）。混ざるとビルドが止まります。

PlatformIO（`platformio.ini`）の設定は残していますが、動作確認をしていない補助的な経路です。

### リリース（Home Assistant の更新の画面）

Home Assistant の更新の画面には、新しい版の要約と「リリースのお知らせを読む」のリンクが出ます。

**要約**: 版を上げたら、ビルドの前に `CHANGES.md` の先頭に `## <版>` の節を足し、利用者に関係する変更を 2〜3 行で書きます（Markdown、255 文字まで）。`tools/package_web.py` がそれを `web/manifest.json` の `release_summary` に入れ、本体は更新を確認するときに読んで Home Assistant に送ります。節がないか長すぎるとビルドが止まります。表示されるのは 2.10.0 以降の本体からです。

**リリースのお知らせ**: 「リリースのお知らせを読む」は、最新の版の GitHub のリリース（`releases/tag/v<版>`。Kconfig の `HEADBOARD_RELEASE_URL`）を開きます。リリースは手で作らず、`main` に push すると GitHub Actions（`pages.yml` の `release`）が `web/` を公開したあとに作ります。

- `web/manifest.json` の版にタグが無ければ、その版になったコミット（版を上げたコミット）にタグ `v<版>` を付け、リリースを作る
- 題名は版を上げたコミットの 1 行目、本文は前の版を上げたコミットの次から、その版を上げたコミットまでのコミットメッセージ（`Co-Authored-By:` の行は除く）。コミットメッセージがそのままリリースのお知らせになるので、変更点は本文に箇条書きで書く
- 2.6.0 以降の版で、リリースの無いものをまとめて作る。タグが既にあれば、そのタグにリリースだけを作る
- Actions のトークンは、ワークフロー（`.github/workflows/`）が今と違う古いコミットに新しくタグを作れない（`HTTP 403: Resource not accessible by integration`）。そのときは手元で `git tag -a v<版> -m <版> <版を上げたコミット>` と `git push origin v<版>` でタグを push してから、Actions を実行し直す（`workflow_dispatch`）
- 本文は手元で `bash tools/release.sh --dry-run` で確かめられる。作ったあとで直したいときは GitHub のリリースの画面で編集する

### ファームウェアの署名

ファームウェアは RSA-3072 の鍵で署名しています（ESP-IDF の「Secure Boot なしの署名付きアプリ」。eFuse は書き込まないので元に戻せます）。本体は無線での更新（本体の設定ページ・Home Assistant）のときに、今動いている版と同じ鍵で署名されているかを確かめ、違えば書き込みません。設定用コードが漏れても、配布元（GitHub）が乗っ取られても、偽のファームウェアは入りません。

- 秘密鍵は `secrets/headboard-signing-key.pem`（`.gitignore` 済み）。**リポジトリにも GitHub にも置かず、別の場所（パスワードマネージャー、暗号化した USB メモリなど）にバックアップしてください**
- 秘密鍵をなくすと、出荷済みの本体を無線で更新できなくなります（USB で書き直せば、新しい鍵の版に移れます）
- 秘密鍵が漏れたら、新しい鍵を作り、すべての本体を USB で書き直してください
- 公開鍵は `keys/headboard-signing-pubkey.pem`。GitHub Actions は、公開する前にこの公開鍵で `web/firmware/headboard-led-ota.bin` の署名を確かめ、合わなければ公開しません（ファームウェアは手元でビルド・署名してコミットする）
- USB での書き込みは今までどおりで、署名は確かめません（本体に触れられる人からの書き換えは防げません。防ぐには Secure Boot v2 が必要で、eFuse を書くので元に戻せません）

鍵を作り直すとき（ESP-IDF の環境で）:

```sh
espsecure.py generate_signing_key --version 2 --scheme rsa3072 secrets/headboard-signing-key.pem
espsecure.py extract_public_key --version 2 --keyfile secrets/headboard-signing-key.pem keys/headboard-signing-pubkey.pem
```

ファームウェアを ESP-IDF で作ったのは、Tailscale を ESP32 上で動かす唯一の選択肢（MicroLink）が ESP-IDF 専用だからです。Arduino では組み込めません。

## 動作確認したこと

- 2.6.0（XIAO ESP32S3 対応、N16R8 への OLED の追加）は、ESP-IDF v5.3.1 で N16R8 用・XIAO 用の両方のビルドが通ること、XIAO 用のパーティション表とフラッシュの大きさ（8MB）、署名を確認しました。OLED の各画面は、描画の処理をパソコン上で動かして画像にして確認しました。N16R8 に OLED（GME-12864-52、SSD1306）をつないだ実機で、OTA での更新、I2C での表示、明るさの効き方（1〜31 の段階的な減光を含む）、180° 回転、BOOT ボタンの案内と短く押したときの再表示、正常になってから 10 秒で画面を消すこと、Home Assistant からライトを操作したときの 5 秒の表示を確認しました。XIAO の実機ではまだ確かめていません（Wi-Fi・Bluetooth、8MB のパーティションでの起動と OTA）
- 2.6.1 は、N16R8 に OLED をつないだ実機で、電源を入れた直後から表示されること、動作中に OLED の線を外してつなぎ直すと表示が戻ることを確認しました
- 2.7.0 は、N16R8 の実機で、中継の地域が本体（東京、7）と違う相手（米国のサーバー上の Home Assistant、シアトル、10）に、追加の中継の接続を通して tailnet 経由で MQTT に接続できること（tailnet につながってから約 35 秒）、TLS の作業領域を PSRAM に移して内蔵 RAM の空きが約 31KB から 47KB（最小 37KB）に増えたこと、mDNS 1.15.1 で `http://headboard-xxxxxx.local/` が開くことを確認しました
- 2.7.1（XIAO の既定の GPIO を専用基板に合わせる）は、N16R8 用・XIAO 用の両方のビルドが通ることと署名を確認しました。XIAO の実機ではまだ確かめていません
- 2.8.0（調光カーブを対数にし、最小・最大のデューティ比を設定できるようにする）は、N16R8 用・XIAO 用の両方のビルドが通ることと署名を確認しました。実機ではまだ確かめていません
- 2.9.0（MicroLink を本家の 1cb8d1c に更新し、中継の地域が違う相手に送る変更を当て直す。tailnet の ACL を本体でも守る）は、XIAO の実機で、tailnet の ACL を本体でも守るようになっても設定ページと MQTT が使えること、更新したあと元のファームウェアに戻らないことを確認しました。このときブローカー（Google Cloud 上のサーバー）とは中継なしで直接つながっていたため、地域が違う中継を通して送る動作は 2.9.0 ではまだ確かめていません
- 2.9.1（XIAO の既定の GPIO を JLCPCB の専用基板に合わせる）は、専用基板の配線（KiCad データ）と既定値が合っていることと、N16R8 用・XIAO 用の両方のビルドが通ること、署名を確認しました。同じ GPIO を設定ページで設定した専用基板の実機で、読書灯・バックライトの点灯を確認しています
- 2.10.0（Home Assistant の更新の画面に新しい版の要約を出す）は、N16R8 用・XIAO 用の両方のビルドが通ること、署名、`manifest.json` に要約が入ることを確認しました。実機と Home Assistant での表示はまだ確かめていません（2.10.0 より新しい版を配布したときに、2.10.0 の本体で表示されます）
- 2.10.1（Tailscale Services に対応するための調査用に、制御サーバーから届く DNSConfig.ExtraRecords と peer の AllowedIPs をログ `ml_svc` に出す。issue #2 の段階 0）は、N16R8 用・XIAO 用の両方のビルドが通ることと署名を確認しました。実機ではまだ確かめていません
- 2.11.0（MQTT ブローカーに Tailscale Services のサービス名を指定できるようにする。issue #2）は、N16R8 用・XIAO 用の両方のビルドが通ることと署名、名前の照合と VIP の見分け方を 2.10.1 の実機のログの値で確かめました。XIAO の実機で、OTA で更新したあと、端末名（yoda:1883）での接続が今までどおり使えること、ブローカーにサービス名 `homeassistant` を指定して 1883（TLS なし）と 8883（TLS）で接続できること、サーバー側で端末自身の 1883 を止めてもサービス経由で接続できることを確認しました
- ESP-IDF v5.3.1 で、ESP32-S3 向けのビルドが通ることを確認しました
- ESP32-S3 のエミュレータ（QEMU、Wi-Fi の代わりに仮想の有線 LAN）上で起動し、本体の設定ページを Chromium で開いて、次を確認しました
  - 設定用コードでのログイン（誤ったコードの拒否）、設定の読み込みと保存、再起動後の自動再接続
  - ログの表示（起動時のログを含む、再接続しても重複しない）、前回の起動のエラーの表示、明るさのスライダー
  - ファームウェアの更新で、ESP32 用でないファイルと一体型イメージを書き込む前に断ること、書き込みの進み具合の表示
- 以前の版で、MQTT の自動探索・状態送信・コマンドでの点灯、Tailscale を有効にしたときの起動、状態表示 LED の切り替えもエミュレータで確認済みです
- 2.1.0 の Home Assistant 連携を、エミュレータと MQTT ブローカーで次のように確認しました
  - 自動探索の設定 40 件がすべて正しい JSON で届くこと、Tailscale を使わないときに Tailscale の 4 件を消すこと
  - 診断情報の送信（60 秒ごと）、ライトの点灯で点灯回数・点灯時間・消費電力・電力量が計算どおりに増えること（1 W・明るさ 255 で 32 秒 → 0.0089 Wh など）
  - 状態表示 LED の明るさ・常時点灯・詳細ログの切り替え、本体を光らせるボタン、再起動ボタン（再起動の理由が「ソフトウェアによる再起動」になる）
  - ブローカーが止まって戻ったときに、再接続の回数が増え、直前のエラーに記録されること
  - 配布元の確認（GitHub Pages に HTTPS で接続し、証明書の確認が通ること）、新しい版の検出、Home Assistant からの更新の開始と進み具合（10% ごと）の送信、失敗したときに元の版のまま動き続けること

実機での確認はまだです。2.1.0 の Home Assistant 連携では、特に次を実機で確かめてください。エミュレータでは確認できませんでした。

- 再起動をまたいで累計と、Home Assistant から変えた設定が残ること（エミュレータではフラッシュへの書き込みが残らないため）
- チップの温度（エミュレータは温度センサーを再現できず、読み取りで止まるため外して試験しました）
- Wi-Fi の電波の強さ・SSID・アクセスポイント・チャンネル（エミュレータは有線 LAN のため）
- Home Assistant からの更新の完了（書き込みの最後の検証まで）。配布元の GitHub Pages を公開してから試してください
- 電源を抜き差しして電圧低下の回数が増えないこと、電源が弱いときに増えること

ほかに、Bluetooth での Wi-Fi 設定（エミュレータは Bluetooth を再現できません）、ファームウェアの更新の完了と自動で前の版に戻ること（エミュレータではフラッシュへの書き込みが残らないため、最後の検証で失敗します）、BOOT ボタンの長押し、`.local` の名前での接続は、実機で確かめる必要があります。LED の実際の色と点灯、PWM での点灯、Wi-Fi 接続、Tailscale への実際の登録と接続、PlatformIO でのビルドも未確認です。

## Tailscale について

ESP32 で動く Tailscale クライアントは、コミュニティ製の [MicroLink](https://github.com/CamM2325/microlink)（MIT ライセンス、ESP-IDF 専用）だけなので、それを `components/microlink/` に同梱しています。

- PSRAM（N16R8・XIAO ともに 8MB）を使い、MicroLink の標準値（受信バッファ 512KB、ピア 16 台）で動かします
- 認証キーが拒否されたことは、MicroLink の状態（`ML_STATE_AUTH_FAILED`）から状態表示 LED で知らせます
- 本家の MicroLink に加えた変更は `components/microlink/VERSION` に記載しています
- tailnet のアクセス制御（ACL）は本体でも守ります（MicroLink の既定）。tailnet の ACL で許していない相手からは、本体の設定ページを開けません
- 中継（DERP）の既定の地域は東京（7）にしています。ほかの地域で使うときは `sdkconfig.defaults` の `CONFIG_ML_DERP_REGION` を変えてください
- 相手（ブローカーなど）の中継の地域が本体と違うとき（例: 米国のサーバー上の Home Assistant）は、その地域の中継にも 1 本だけ追加で接続して送ります（2.7.0 から。本家の MicroLink は自分の地域にしか接続しないため、届きませんでした）。TLS の作業領域は PSRAM に置いています（2.7.0 から。ESP-IDF の既定の内蔵 RAM では空きが足りないため）。PSRAM の空きが 96KB 未満のときは、追加の接続はしません。60 秒使わなければ切ります
- MicroLink は公式のクライアントではないため、Tailscale 側の仕様変更で動かなくなる可能性があります

## ライセンス

このプロジェクトのソース（`main/`、`web/index.html`、`tools/` など）は [MIT ライセンス](LICENSE) です。

同梱している MicroLink（MIT、改変あり）、wireguard-lwip（BSD 3-Clause）、ESP Web Tools（Apache-2.0）、mDNS（Apache-2.0）、QR Code Generator（MIT）と、ファームウェアに組み込まれる ESP-IDF などは、それぞれのライセンスに従います。一覧と著作権表示は [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) にまとめています。配布しているファームウェアにもこれらが含まれるため、設定ページの下部からも同じ内容を見られるようにしています。
