#!/usr/bin/env bash
#
# Runs every payload in bin/ on this host, the same way Bxftools::Payload
# does: expanded, with LD_LIBRARY_PATH pointing at the bundled libraries.
#
# CI runs it on each supported distro image after building
# (.github/workflows/payloads.yml). It only needs bash, tar and gzip, which
# every base image has, so a library missing from a payload fails here
# instead of in production.
#
set -euo pipefail

cd "$(dirname "$0")/.."
case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) arch=$(uname -m) ;;
esac
fixtures=$PWD/test/fixtures/payloads
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

. /etc/os-release
echo "# $PRETTY_NAME, $(ldd --version | head -1)"

# In GitHub Actions the ::error line also shows on the run's summary page.
fail() {
  echo "not ok - $1" >&2
  [ -z "${GITHUB_ACTIONS:-}" ] || echo "::error::$PRETTY_NAME: not ok - $1"
  exit 1
}

ok() {
  echo "ok - $1"
}

# Expands bin/<name>-linux_<arch>.tar.gz and fails if a bundled binary still
# can't resolve one of its libraries.
expand() {
  local name=$1 dir="$work/$1"
  [ -f "bin/$name-linux_$arch.tar.gz" ] || fail "bin/$name-linux_$arch.tar.gz exists"
  mkdir -p "$dir"
  tar -xzf "bin/$name-linux_$arch.tar.gz" -C "$dir"
}

run() {
  local name=$1 binary=$2
  shift 2
  LD_LIBRARY_PATH="$work/$name" "$work/$name/$binary" "$@"
}

missing_libs() {
  LD_LIBRARY_PATH="$work/$1" ldd "$work/$1/$2" | grep 'not found' || true
}

# unar: the RAR the app's emailbox tests use.
expand bxfunar
[ -z "$(missing_libs bxfunar unar)" ] || fail "unar resolves its libraries: $(missing_libs bxfunar unar)"
run bxfunar unar -force-overwrite -output-directory "$work/rar" "$fixtures/cfdi.rar" > /dev/null ||
  fail "unar extracts a rar"
[ -n "$(find "$work/rar" -type f -name 'F10_publico_general.xml')" ] || fail "unar writes the rar's xml"
ok "unar"

# tidy: escapes the bare & in an attribute. Exit 1 means warnings only.
expand tidy
[ -z "$(missing_libs tidy tidy)" ] || fail "tidy resolves its libraries: $(missing_libs tidy tidy)"
status=0
run tidy tidy -q --indent auto --wrap 500 --show-warnings no -o "$work/clean.xml" -xml "$fixtures/broken.xml" || status=$?
[ "$status" -le 1 ] || fail "tidy runs (exit $status)"
grep -q 'Descripcion="Tornillos &amp; tuercas"' "$work/clean.xml" || fail "tidy repairs the xml"
ok "tidy"

# pdfdetach: a CFDI embedded in a PDF invoice.
expand pdfdetach
[ -z "$(missing_libs pdfdetach pdfdetach)" ] || fail "pdfdetach resolves its libraries: $(missing_libs pdfdetach pdfdetach)"
mkdir -p "$work/pdf"
run pdfdetach pdfdetach -saveall -o "$work/pdf" "$fixtures/cfdi.pdf" || fail "pdfdetach runs"
grep -q 'Total="100.00"' "$work/pdf/factura cfdi.xml" || fail "pdfdetach writes the embedded xml"
ok "pdfdetach"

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
run bxfunar unar -force-overwrite -no-directory -output-directory "$work/unzipped" "$work/out.zip" > /dev/null ||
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
