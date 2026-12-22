#!/usr/bin/env bash
#
# Runs this host's payloads from bin/ the same way Bxftools::Payload does:
# expanded, with LD_LIBRARY_PATH pointing at the bundled libraries.
#
# `rake payloads:build` and CI (.github/workflows/payloads.yml) run it in a
# fresh container of each image in script/platforms after building, with
# PRISTINE=1. It only needs bash, tar and gzip, which every base image has, so
# a library missing from a payload fails here instead of in production. With
# PRISTINE=1 it also fails when a payload carries a library the host already
# has: on a base image, that is one the payload did not need.
#
set -euo pipefail

cd "$(dirname "$0")/.."
. script/platform.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# A writable copy, as the app's files are: tidy 5.6 opens its input for
# writing, and fails on a read-only one (the repo may be mounted that way).
cp -r test/fixtures/payloads "$work/fixtures"
fixtures=$work/fixtures

echo "# $PRETTY_NAME ($suffix), $(ldd --version | head -1)"

# In GitHub Actions the ::error line also shows on the run's summary page.
fail() {
  echo "not ok - $1" >&2
  [ -z "${GITHUB_ACTIONS:-}" ] || echo "::error::$PRETTY_NAME: not ok - $1"
  exit 1
}

ok() {
  echo "ok - $1"
}

expand() {
  local name=$1 dir="$work/$1"
  [ -f "bin/$name-$suffix.tar.gz" ] || fail "bin/$name-$suffix.tar.gz exists"
  mkdir -p "$dir"
  tar -xzf "bin/$name-$suffix.tar.gz" -C "$dir"
}

run() {
  local name=$1 binary=$2
  shift 2
  LD_LIBRARY_PATH="$work/$name" "$work/$name/$binary" "$@"
}

# Expands a native payload and checks its libraries: none the binary needs is
# missing, and on a base image none it carries is one the host already has.
expand_native() {
  local name=$1 binary=$2 missing spare
  expand "$name"
  missing=$(LD_LIBRARY_PATH="$work/$name" ldd "$work/$name/$binary" | grep 'not found' || true)
  [ -z "$missing" ] || fail "$binary resolves its libraries: $missing"
  [ -n "${PRISTINE:-}" ] || return 0
  spare=$(comm -12 <(ls "$work/$name" | sort) <(ldconfig -p | awk '$2 ~ /^\(/ { print $1 }' | sort -u) | tr '\n' ' ')
  [ -z "$spare" ] || fail "$name carries only the libraries the base image lacks (spare: $spare)"
}

# unar: the RAR the app's emailbox tests use.
expand_native bxfunar unar
run bxfunar unar -force-overwrite -output-directory "$work/rar" "$fixtures/cfdi.rar" > /dev/null 2>&1 ||
  fail "unar extracts a rar"
[ -n "$(find "$work/rar" -type f -name 'F10_publico_general.xml')" ] || fail "unar writes the rar's xml"
ok "unar"

# tidy: escapes the bare & in an attribute. Exit 1 means warnings only.
expand_native tidy tidy
status=0
run tidy tidy -q --indent auto --wrap 500 --show-warnings no -o "$work/clean.xml" -xml "$fixtures/broken.xml" || status=$?
[ "$status" -le 1 ] || fail "tidy runs (exit $status)"
grep -q 'Descripcion="Tornillos &amp; tuercas"' "$work/clean.xml" || fail "tidy repairs the xml"
ok "tidy"

# pdfdetach: a CFDI embedded in a PDF invoice.
expand_native pdfdetach pdfdetach
mkdir -p "$work/pdf"
run pdfdetach pdfdetach -saveall -o "$work/pdf" "$fixtures/cfdi.pdf" || fail "pdfdetach runs"
grep -q 'Total="100.00"' "$work/pdf/factura cfdi.xml" || fail "pdfdetach writes the embedded xml"
ok "pdfdetach"

# tnef: an Outlook winmail.dat read from stdin, the way the app's tinnef gem
# calls it.
expand_native tnef tnef
mkdir -p "$work/winmail"
run tnef tnef -K -C "$work/winmail" < "$fixtures/winmail.dat" || fail "tnef runs"
entries=$(cd "$work/winmail" && find . -type f | sort | tr '\n' ' ')
[ "$entries" = "./bookmark.htm ./zappa_av1.jpg " ] || fail "tnef unpacks the attachments (got: $entries)"
ok "tnef"

# bxfzip: build an archive in two batches, then drop the last entry, and read
# the result back with unar.
expand bxfzip
mkdir -p "$work/zip/a" "$work/zip/b"
echo rick > "$work/zip/a/rick.txt"
echo morty > "$work/zip/a/morty.txt"
echo summer > "$work/zip/b/summer.txt"
run bxfzip bxfzip -z "$work/out.zip" -p "$work/zip/a" || fail "bxfzip creates a zip"
run bxfzip bxfzip -z "$work/out.zip" -p "$work/zip/b" || fail "bxfzip appends to a zip"
run bxfzip bxfzip -z "$work/out.zip" -d summer.txt || fail "bxfzip deletes from a zip"
run bxfunar unar -force-overwrite -no-directory -output-directory "$work/unzipped" "$work/out.zip" > /dev/null 2>&1 ||
  fail "bxfzip's zip opens"
entries=$(cd "$work/unzipped" && find . -type f | sort | tr '\n' ' ')
[ "$entries" = "./morty.txt ./rick.txt " ] || fail "bxfzip's zip has the right entries (got: $entries)"
ok "bxfzip"

# emlunpack: an attachment with an RFC 2047 encoded, accented filename.
expand emlunpack
mkdir -p "$work/eml"
cp "$fixtures/attachment.eml" "$work/eml/"
run emlunpack emlunpack -p "$work/eml" -o "$work/attachments" > /dev/null || fail "emlunpack runs"
[ -f "$work/attachments/Factura señor ñandú.xml" ] ||
  fail "emlunpack decodes the filename (got: $(ls "$work/attachments" 2> /dev/null))"
grep -q 'Total="100.00"' "$work/attachments/Factura señor ñandú.xml" || fail "emlunpack writes the attachment"
ok "emlunpack"
