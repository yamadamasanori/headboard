#!/bin/bash
# web/manifest.json の版ごとに、タグ v<版> と GitHub のリリースを作る（.github/workflows/pages.yml から呼ぶ）。
# Home Assistant の更新の「リリースのお知らせを読む」（Kconfig の HEADBOARD_RELEASE_URL）はこのリリースを指す。
#
#   tools/release.sh            FIRST 以降の版のうち、リリースの無いものを作る（gh と GH_TOKEN が要る）
#   tools/release.sh --dry-run  リリースの無い版（gh が使えなければタグの無い版）の本文を表示するだけ
#
# 版の区切り: manifest.json の版がその版になったコミット（以下「版のコミット」）にタグを付ける。
# リリースの本文は、前の版のコミットの次から、この版のコミットまでのコミットのメッセージ。
#
# GitHub Actions のトークンは、ワークフロー（.github/workflows/）が今と違う古いコミットに新しく
# タグを作れない（HTTP 403: Resource not accessible by integration）。そのときは手元で
#   git tag -a v<版> -m <版> <版のコミット> && git push origin v<版>
# としてタグを push すれば、次の実行でそのタグにリリースだけを作る（--verify-tag）。
set -euo pipefail
cd "$(dirname "$0")/.."

FIRST=2.6.0   # これより古い版はリリースを作らない（タグだけを手で付けていた）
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

has_release() {  # <版>
    if [ "$DRY_RUN" = 1 ] && ! command -v gh >/dev/null; then
        git rev-parse -q --verify "refs/tags/v$1" >/dev/null
    else
        gh release view "v$1" >/dev/null 2>&1
    fi
}

prev=""
for v in "${order[@]}"; do
    c=${start[$v]}
    from=$prev
    prev=$c
    [ "$(printf '%s\n%s\n' "$FIRST" "$v" | sort -V | head -n1)" = "$FIRST" ] || continue
    has_release "$v" && continue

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
    elif git rev-parse -q --verify "refs/tags/v$v" >/dev/null; then
        echo "creating release v$v from the existing tag"
        gh release create "v$v" --verify-tag --title "$title" --notes-file "$notes"
    else
        echo "creating tag and release v$v at $c"
        gh release create "v$v" --target "$c" --title "$title" --notes-file "$notes"
    fi
    rm -f "$notes"
done
