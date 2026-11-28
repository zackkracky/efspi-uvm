#!/usr/bin/env bash
# Vendor the EF_SPI RTL and its EF_IP_UTIL dependency at pinned commits.
#   scripts/vendor.sh [--force] [DEST]   fetch, copy unmodified, write DEST/UPSTREAM.md
#   scripts/vendor.sh --check [DEST]     verify DEST files against hashes in DEST/UPSTREAM.md
# DEST defaults to dut. Files are copied byte for byte; nothing is patched.
set -euo pipefail

SPI_URL=https://github.com/efabless/EF_SPI.git
SPI_COMMIT=33584f03b7b928a18c146d9de489cac04c0db307   # main, 2025-02-06
UTIL_URL=https://github.com/efabless/EF_IP_UTIL.git
UTIL_TAG=EF_IP_UTIL-v1.0.0                             # named in EF_SPI ip/dependencies.json
UTIL_COMMIT=a2b3fb666b2e6e26d733c1086abd027871092cb8   # that tag, 2025-01-13

# Upstream path -> licence (as stated in each file's header or the repo docs)
SPI_FILES=(
  "hdl/rtl/EF_SPI.v|Apache-2.0"
  "hdl/rtl/spi_master.v|LGPL-2.1-or-later"
  "hdl/rtl/bus_wrappers/EF_SPI_APB.v|Apache-2.0"
  "EF_SPI.yaml|Apache-2.0 (info.license in the file)"   # register spec, input to RAL generation
  "EF_SPI.pdf|not stated; upstream repo has no LICENSE file"   # datasheet, input to the reference model
)
UTIL_FILES=(
  "hdl/ef_util_lib.v|Apache-2.0"
)
# Compile order for the simulator (paths relative to repo root, rewritten for DEST)
RTL_ORDER=(EF_IP_UTIL/hdl/ef_util_lib.v EF_SPI/hdl/rtl/spi_master.v
           EF_SPI/hdl/rtl/EF_SPI.v EF_SPI/hdl/rtl/bus_wrappers/EF_SPI_APB.v)

die() { echo "vendor.sh: $*" >&2; exit 1; }

mode=fetch; force=0; dest=dut
for a in "$@"; do
  case "$a" in
    --check) mode=check ;;
    --force) force=1 ;;
    -*) die "unknown option $a" ;;
    *) dest="${a%/}" ;;
  esac
done

if [ "$mode" = check ]; then
  [ -f "$dest/UPSTREAM.md" ] || die "$dest/UPSTREAM.md not found"
  # Hash lines sit between the two marker comments; paths are relative to DEST
  sums=$(mktemp); trap 'rm -f "$sums"' EXIT
  sed -n '/<!-- sha256-begin -->/,/<!-- sha256-end -->/p' "$dest/UPSTREAM.md" \
    | grep -E '^[0-9a-f]{64}  ' > "$sums" || die "no hashes in UPSTREAM.md"
  (cd "$dest" && sha256sum --quiet -c "$sums") || die "$dest differs from UPSTREAM.md"
  # Also reject files that are present but not listed
  extra=$(cd "$dest" && find . -type f ! -path ./UPSTREAM.md | sed 's|^\./||' | LC_ALL=C sort \
          | comm -23 - <(cut -c67- "$sums" | LC_ALL=C sort))
  [ -z "$extra" ] || die "unlisted files in $dest: $extra"
  echo "vendor.sh: $dest matches UPSTREAM.md ($(wc -l < "$sums") files)"
  exit 0
fi

if [ -e "$dest" ] && [ -n "$(ls -A "$dest" 2>/dev/null)" ] && [ $force = 0 ]; then
  die "$dest is not empty; re-run with --force to replace it"
fi

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

# Shallow-fetch exactly one commit and refuse anything else
fetch() {  # url commit dir
  git init -q "$3"
  git -C "$3" fetch -q --depth 1 "$1" "$2"
  git -C "$3" checkout -q FETCH_HEAD
  [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || die "$1: got $(git -C "$3" rev-parse HEAD), want $2"
}
fetch "$SPI_URL"  "$SPI_COMMIT"  "$work/src/EF_SPI"
fetch "$UTIL_URL" "$UTIL_COMMIT" "$work/src/EF_IP_UTIL"
# The tag must still point at the pinned commit (catches a moved tag)
refs=$(git ls-remote "$UTIL_URL" "refs/tags/$UTIL_TAG*")
tag_commit=$(grep -F "refs/tags/$UTIL_TAG^{}" <<<"$refs" | cut -f1)   # annotated: peeled commit
[ -n "$tag_commit" ] || tag_commit=$(grep -F "refs/tags/$UTIL_TAG" <<<"$refs" | head -1 | cut -f1)
[ "$tag_commit" = "$UTIL_COMMIT" ] || die "$UTIL_TAG now points at $tag_commit, pinned $UTIL_COMMIT"

out="$work/out"
copy() {  # repo entry
  local p="${2%%|*}"
  mkdir -p "$out/$1/$(dirname "$p")"
  cp "$work/src/$1/$p" "$out/$1/$p"
}
for e in "${SPI_FILES[@]}";  do copy EF_SPI "$e"; done
for e in "${UTIL_FILES[@]}"; do copy EF_IP_UTIL "$e"; done

# Filelist for the Makefile, compile order, paths relative to repo root
for f in "${RTL_ORDER[@]}"; do echo "$dest/$f"; done > "$out/rtl.f"

commit_date() { git -C "$work/src/$1" log -1 --format=%cs; }
{
  echo "# Upstream sources"
  echo
  echo "Written by scripts/vendor.sh. Do not edit; re-run the script to re-vendor."
  echo "Files are unmodified copies; original headers are kept."
  echo
  echo "| Repo | Ref | Commit | Date |"
  echo "|---|---|---|---|"
  echo "| $SPI_URL | main | $SPI_COMMIT | $(commit_date EF_SPI) |"
  echo "| $UTIL_URL | $UTIL_TAG | $UTIL_COMMIT | $(commit_date EF_IP_UTIL) |"
  echo
  echo "Not vendored: EF_SPI README.md (register table, part of the spec); read it at"
  echo "${SPI_URL%.git}/blob/$SPI_COMMIT/README.md"
  echo
  echo "| File | Licence |"
  echo "|---|---|"
  for e in "${SPI_FILES[@]}";  do echo "| EF_SPI/${e%%|*} | ${e##*|} |"; done
  for e in "${UTIL_FILES[@]}"; do echo "| EF_IP_UTIL/${e%%|*} | ${e##*|} |"; done
  echo
  echo "SHA-256, paths relative to this directory (checked by scripts/vendor.sh --check):"
  echo
  echo "<!-- sha256-begin -->"
  echo '```'
  (cd "$out" && find . -type f ! -path ./UPSTREAM.md | sed 's|^\./||' | LC_ALL=C sort | xargs sha256sum)
  echo '```'
  echo "<!-- sha256-end -->"
} > "$out/UPSTREAM.md"

rm -rf "$dest"
mkdir -p "$(dirname "$dest")"
mv "$out" "$dest"
echo "vendor.sh: wrote $dest ($(find "$dest" -type f | wc -l) files)"
