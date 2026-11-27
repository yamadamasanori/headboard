#!/usr/bin/env python3
"""ビルド結果から、web/ に書き込み用ファイルとライセンス表示を用意する。

  web/firmware/headboard-led-boot.bin    USB で書き込む用：ブートローダーとパーティション表（アドレス 0 から）
  web/firmware/headboard-led-otadata.bin USB で書き込む用：起動するアプリの選択を初期化する（ota_0 から起動）
  web/firmware/headboard-led-ota.bin     アプリ。USB では ota_0 に書き込み、本体の設定ページからの Wi-Fi 更新にも使う

ボードごとに置き場所を分ける（本体は自分のボードの manifest.json だけを見て更新を探す）
  N16R8 : web/manifest.json、web/firmware/headboard-led-*.bin
  XIAO  : web/xiao/manifest.json、web/xiao/firmware/headboard-led-xiao-*.bin

USB で書き込むときは、設定の保存領域（nvs）には書き込まない（1 つのイメージにまとめると、
間の nvs も空のデータで上書きされて、設定が消えてしまうため）

使い方（ESP-IDF の環境で、プロジェクトのルートから）:
    idf.py build
    python tools/package_web.py
    idf.py -B build-xiao -DHB_BOARD=xiao build
    python tools/package_web.py build-xiao
"""
import json
import pathlib
import re
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parent.parent
build = root / (sys.argv[1] if len(sys.argv) > 1 else "build")
web = root / "web"

# ボードは sdkconfig で決まる。置き場所とファイル名の先頭は main/board.h の BOARD_FW_PREFIX と合わせる
sdkconfig = json.loads((build / "config" / "sdkconfig.json").read_text())
if sdkconfig.get("HEADBOARD_BOARD_XIAO"):
    board, out_dir, prefix = "XIAO ESP32S3", web / "xiao", "headboard-led-xiao"
else:
    board, out_dir, prefix = "ESP32-S3 N16R8", web, "headboard-led"
fw = out_dir / "firmware"
out_boot = fw / f"{prefix}-boot.bin"
out_otadata = fw / f"{prefix}-otadata.bin"
out_ota = fw / f"{prefix}-ota.bin"

target = json.loads((build / "project_description.json").read_text())["target"]  # esp32s3 など
chip_family = {"esp32s3": "ESP32-S3"}[target]
version = re.search(r'#define FW_VERSION "([^"]+)"', (root / "main" / "app_config.h").read_text()).group(1)

# Home Assistant の更新の画面に出す要約（release_summary）。CHANGES.md の「## <版>」の節から取る
m = re.search(rf"^## {re.escape(version)}[ \t]*\n(.*?)(?=^## |\Z)", (root / "CHANGES.md").read_text(encoding="utf-8"),
              re.M | re.S)
summary = m.group(1).strip() if m else ""
if not summary:
    sys.exit(f"CHANGES.md に「## {version}」の要約がありません")
if len(summary) > 255:  # Home Assistant の上限（文字数）
    sys.exit(f"CHANGES.md の {version} の要約が長すぎます（{len(summary)} 文字。255 文字まで）")

flasher = json.loads((build / "flasher_args.json").read_text())
offset = lambda name: int(flasher[name]["offset"], 16)
# nvs（0x9000〜）より前に収まっていることを確かめてから、ブートローダーとパーティション表をまとめる
if offset("partition-table") + 0x1000 > 0x9000:
    sys.exit("パーティション表が nvs の領域に重なっています")
fw.mkdir(parents=True, exist_ok=True)
subprocess.run(
    [sys.executable, "-m", "esptool", "--chip", target, "merge_bin", "-o", str(out_boot),
     flasher["bootloader"]["offset"], flasher["bootloader"]["file"],
     flasher["partition-table"]["offset"], flasher["partition-table"]["file"]],
    cwd=build, check=True,
)
out_otadata.write_bytes((build / flasher["otadata"]["file"]).read_bytes())
out_ota.write_bytes((build / flasher["app"]["file"]).read_bytes())
if out_dir == web:
    (fw / "headboard-led.bin").unlink(missing_ok=True)  # 2.3.0 までの一体型イメージ

manifest = {
    "name": f"ヘッドボードLED（{board}）",
    "version": version,
    "release_summary": summary,
    "new_install_prompt_erase": True,
    "builds": [{"chipFamily": chip_family, "parts": [
        {"path": "firmware/" + out_boot.name, "offset": offset("bootloader")},
        {"path": "firmware/" + out_otadata.name, "offset": offset("otadata")},
        {"path": "firmware/" + out_ota.name, "offset": offset("app")},
    ]}],
}
(out_dir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

# ファームウェアと一緒にライセンス表示も配布する（設定ページからリンク）
for name, dst in (("LICENSE", "LICENSE.txt"), ("THIRD_PARTY_NOTICES.md", "THIRD_PARTY_NOTICES.txt")):
    (web / dst).write_bytes((root / name).read_bytes())
print(f"wrote {out_boot.relative_to(root)}, {out_otadata.relative_to(root)}, {out_ota.relative_to(root)} and "
      f"{(out_dir / 'manifest.json').relative_to(root)} (version {version}, {chip_family}, {board})")
