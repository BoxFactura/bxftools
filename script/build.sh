#!/usr/bin/env bash
#
# Builds the payloads in bin/ for the distro it runs on, named the way the
# bxfzip gem named its binaries: <name>-<distro>-<version>_<arch>.tar.gz
# (bxfunar-ubuntu-24.04_amd64.tar.gz, tidy-debian-12_amd64.tar.gz).
#
#   script/build.sh [all|unar|tidy|pdfdetach|tnef|bxfzip|emlunpack]...
#
# Runs as root in a fresh container of the distro's base image, once for each
# image in script/platforms: `rake payloads:build` does that locally, and
# .github/workflows/payloads.yml in CI. Both then run script/smoke_test.sh in
# another fresh container before the results are kept.
#
# The native tools are the distro's own packages, so every platform gets the
# version it maintains. A payload carries the binary and only the shared
# libraries the base image lacks: what the image already has (glibc, libstdc++,
# zlib ...) is on every host of that release, and resolves from there.
#
set -euo pipefail

cd "$(dirname "$0")/.."
root=$PWD
. script/platform.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The base image's libraries, listed before anything is installed.
ldconfig -p | awk '$2 ~ /^\(/ { print $1 }' | sort -u > "$work/base-libs"

# Debian 11 left the mirrors for archive.debian.org when its LTS ended.
if [ "${VERSION_CODENAME:-}" = bullseye ]; then
  sed -i 's|deb.debian.org|archive.debian.org|; /bullseye-updates/d' /etc/apt/sources.list
  echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99archive
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq

apt_install() {
  apt-get install -y -qq --no-install-recommends "$@" > /dev/null
}

# Reproducible archive of a directory's contents.
pack() {
  local name=$1 dir=$2
  local archive="$root/bin/$name-$suffix.tar.gz"
  tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$dir" -cf - . | gzip -9n > "$archive"
  echo "built bin/$name-$suffix.tar.gz ($(du -h "$archive" | cut -f1)): $(ls "$dir" | tr '\n' ' ')"
}

# A distro binary plus the shared libraries it links that the base image
# lacks, each named by the soname the binary looks up.
pack_native() {
  local name=$1 binary=$2
  local dir="$work/$name"
  mkdir -p "$dir"
  install -m755 "$binary" "$dir/$(basename "$binary")"
  ldd "$binary" | awk '$2 == "=>" && $3 ~ /^\// { print $1, $3 }' | while read -r soname path; do
    grep -qxF "$soname" "$work/base-libs" && continue
    install -m644 -T "$(readlink -f "$path")" "$dir/$soname"
  done
  pack "$name" "$dir"
}

# A Python tool from src/<name>/ frozen with PyInstaller, which bundles the
# interpreter and what the tool imports. Extra arguments go to PyInstaller.
pack_python() {
  local name=$1 deps_flag=$2
  shift 2
  local venv="$work/venv-$name"
  python3 -m venv "$venv"
  "$venv/bin/pip" install -q --upgrade pip
  "$venv/bin/pip" install -q pyinstaller
  "$venv/bin/pip" install -q $deps_flag -r "src/$name/requirements.txt"
  PYTHONHASHSEED=0 "$venv/bin/pyinstaller" --noconfirm --clean --log-level WARN --name "$name" \
    --distpath "$work/dist" --workpath "$work/build-$name" --specpath "$work/spec-$name" \
    "$@" "$root/src/$name/$name.py"
}

python_deps() {
  apt_install python3 python3-venv python3-dev build-essential git ca-certificates
}

build_unar() {
  apt_install unar
  pack_native bxfunar /usr/bin/unar
}

build_tidy() {
  apt_install tidy
  pack_native tidy /usr/bin/tidy
}

build_pdfdetach() {
  apt_install poppler-utils
  pack_native pdfdetach /usr/bin/pdfdetach
}

build_tnef() {
  apt_install tnef
  pack_native tnef /usr/bin/tnef
}

# One file: PyInstaller unpacks it to a temp dir on every run, which is fine
# for one call per zip batch.
build_bxfzip() {
  python_deps
  pack_python bxfzip "" --onefile
  mkdir -p "$work/bxfzip-payload"
  install -m755 "$work/dist/bxfzip" "$work/bxfzip-payload/bxfzip"
  pack bxfzip "$work/bxfzip-payload"
}

# One folder: emlunpack runs once per email, so skip onefile's unpacking on
# every call. Bundles libmagic and its database (see src/emlunpack/rthook_magic.py).
build_emlunpack() {
  python_deps
  apt_install file
  pack_python emlunpack --no-deps --onedir \
    --add-data "/usr/lib/file/magic.mgc:." \
    --runtime-hook "$root/src/emlunpack/rthook_magic.py" \
    --collect-data publicsuffixlist
  pack emlunpack "$work/dist/emlunpack"
}

tools=("${@:-all}")
[ "${tools[0]}" = all ] && tools=(unar tidy pdfdetach tnef bxfzip emlunpack)
for tool in "${tools[@]}"; do
  "build_$tool"
done

# Hand the files to whoever owns bin/: the host user, whether the container
# engine is rootful (root here is root there) or rootless (root here is them).
chown --reference="$root/bin" "$root"/bin/*-"$suffix".tar.gz
