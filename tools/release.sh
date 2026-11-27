#!/bin/bash
# web/manifest.json の版ごとに、タグ v<版> と GitHub のリリースを作る（.github/workflows/pages.yml から呼ぶ）。
# Home Assistant の更新の「リリースのお知らせを読む」（Kconfig の HEADBOARD_RELEASE_URL）はこのリリースを指す。
#
#   tools/release.sh            ある中で一番新しいタグより新しい版のうち、タグの無いものを作る（gh と GH_TOKEN が要る）
#   tools/release.sh --dry-run  作るタグとリリースの本文を表示するだけ
#
# 版の区切り: manifest.json の版がその版になったコミット（以下「版のコミット」）にタグを付ける。
# リリースの本文は、前の版のコミットの次から、この版のコミットまでのコミットのメッセージ。
set -euo pipefail
cd "$(dirname "$0")/.."

DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

manifest_version() {  # <コミット>
    git show "$1:web/manifest.json" 2>/dev/null | sed -n 's/^ *"version": *"\([^"]*\)".*/\1/p' | head -n1
}

# 版のコミットを古い順に「版 コミット」で並べる（同じ版が後で再び現れても最初のものを使う）
declare -A start=()
order=()
while read -r c; do
    v=$(manifest_version "$c")
    [ -n "$v" ] || continue
    if [ -z "${start[$v]:-}" ]; then
        start[$v]=$c
        order+=("$v")
    fi
done < <(git log --reverse --format=%H -- web/manifest.json)

latest_tag=$(git tag -l 'v*' | sed 's/^v//' | sort -V | tail -n1)

prev=""
for v in "${order[@]}"; do
    c=${start[$v]}
    from=$prev
    prev=$c
    git rev-parse -q --verify "refs/tags/v$v" >/dev/null && continue
    # 既にあるタグより古い版は作らない（タグを付け始める前の版）
    if [ -n "$latest_tag" ] && [ "$(printf '%s\n%s\n' "$latest_tag" "$v" | sort -V | tail -n1)" != "$v" ]; then
        continue
    fi

    title=$(git log -1 --format=%s "$c")
    notes=$(mktemp)
    range=${from:+$from..}$c
    for h in $(git log --reverse --format=%H "$range"); do
        printf '### %s\n\n' "$(git log -1 --format=%s "$h")"
        git log -1 --format=%b "$h" | grep -v '^Co-Authored-By:' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'
        printf '\n'
    done >"$notes"

    if [ "$DRY_RUN" = 1 ]; then
        echo "=== v$v → $(git log -1 --format='%h' "$c"): $title"
        cat "$notes"
    else
        echo "creating release v$v at $c"
        gh release create "v$v" --target "$c" --title "$title" --notes-file "$notes"
    fi
    rm -f "$notes"
done
