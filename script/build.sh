#!/usr/bin/env bash
#
# Builds the payloads in bin/ as <name>-linux_<arch>.tar.gz.
#
#   script/build.sh [all|unar|tidy|pdfdetach|bxfzip|emlunpack]
#
# Runs as root inside the OLDEST supported distro (Ubuntu 22.04, glibc 2.35).
# A binary linked against an older glibc runs on every newer one, so this one
# build covers every supported platform. Each payload carries every shared
# library it needs except glibc itself.
#
# CI runs it in an ubuntu:22.04 container (.github/workflows/payloads.yml) and
# then runs script/smoke_test.sh on every supported distro before committing
# the results. Locally: `rake payloads:build` (needs podman or docker).
#
set -euo pipefail

cd "$(dirname "$0")/.."
root=$PWD
case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) arch=$(uname -m) ;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq

apt_install() {
  apt-get install -y -qq --no-install-recommends "$@" > /dev/null
}

# Reproducible-ish archive of a directory's contents.
pack() {
  local name=$1 dir=$2
  tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$dir" -cf - . |
    gzip -9n > "$root/bin/$name-linux_$arch.tar.gz"
  echo "built bin/$name-linux_$arch.tar.gz ($(du -h "$root/bin/$name-linux_$arch.tar.gz" | cut -f1))"
}

# A distro binary plus every shared library it links, named by the soname it
# looks up. glibc is left out: every host has it, and it must match the host.
pack_native() {
  local name=$1 binary=$2
  local dir="$work/$name"
  mkdir -p "$dir"
  install -m755 "$binary" "$dir/$(basename "$binary")"
  ldd "$binary" | awk '$2 == "=>" && $3 ~ /^\// { print $1, $3 }' | while read -r soname path; do
    case "$soname" in
      ld-linux* | libc.so.* | libm.so.* | libpthread.so.* | libdl.so.* | librt.so.* | libresolv.so.* | libutil.so.* | libanl.so.* | libnsl.so.*) continue ;;
    esac
    install -m644 -T "$(readlink -f "$path")" "$dir/$soname"
  done
  pack "$name" "$dir"
}

# A Python tool from src/<name>/ frozen with PyInstaller. Extra arguments go
# to PyInstaller.
pack_python() {
  local name=$1 deps_flag=$2
  shift 2
  local venv="$work/venv-$name"
  python3 -m venv "$venv"
  "$venv/bin/pip" install -q --upgrade pip
  "$venv/bin/pip" install -q pyinstaller==6.11.1
  "$venv/bin/pip" install -q $deps_flag -r "src/$name/requirements.txt"
  "$venv/bin/pyinstaller" --noconfirm --clean --log-level WARN --name "$name" \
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

# One file: PyInstaller unpacks it to a temp dir on every run, which is fine
# for one call per zip batch.
build_bxfzip() {
  python_deps
  pack_python bxfzip ""  --onefile
  mkdir -p "$work/bxfzip-payload"
  install -m755 "$work/dist/bxfzip" "$work/bxfzip-payload/bxfzip"
  pack bxfzip "$work/bxfzip-payload"
}

# One folder: emlunpack runs once per email, so skip onefile's unpacking on
# every call. Bundles libmagic's database (see src/emlunpack/rthook_magic.py).
build_emlunpack() {
  python_deps
  apt_install libmagic1
  pack_python emlunpack --no-deps --onedir \
    --add-data "/usr/lib/file/magic.mgc:." \
    --runtime-hook "$root/src/emlunpack/rthook_magic.py" \
    --collect-data publicsuffixlist
  pack emlunpack "$work/dist/emlunpack"
}

tools=("${@:-all}")
[ "${tools[0]}" = all ] && tools=(unar tidy pdfdetach bxfzip emlunpack)
for tool in "${tools[@]}"; do
  "build_$tool"
done

# Hand the files back to the host user when run through a rootful container.
if [ -n "${HOST_UID:-}" ]; then
  chown "$HOST_UID:${HOST_GID:-$HOST_UID}" "$root"/bin/*-linux_*.tar.gz
fi
