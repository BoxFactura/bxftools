# Sourced by build.sh and smoke_test.sh. Sets $suffix to this host's platform
# the way Bxftools::Payload#suffix does: ubuntu-24.04_amd64, debian-12_amd64.
. /etc/os-release
version=${VERSION_ID:-}
distro="${ID:-unknown}${version:+-$version}"
case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) arch=$(uname -m) ;;
esac
suffix=${BXFTOOLS_SUFFIX:-${distro}_$arch}
