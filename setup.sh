#!/usr/bin/env bash
# Installs a Gno release for the setup-gno action.
#
# The action passes its inputs as environment variables, never as text spliced
# into this script, so a workflow cannot inject shell through them. Every
# binary is checked against the release's CHECKSUMS.txt before it is used.
set -euo pipefail
set -f # tools is split on spaces below: no file name expansion

repo=gnolang/gno
version=${INPUT_VERSION:-latest}
tools=${INPUT_TOOLS:-gno}
token=${INPUT_TOKEN:-}
unset INPUT_TOKEN # nothing this script starts needs it

fail() { # escaped as workflow commands require, since it may quote an input
  local msg="$*"
  msg=${msg//\%/%25}
  msg=${msg//$'\r'/%0D}
  msg=${msg//$'\n'/%0A}
  echo "::error title=setup-gno::$msg"
  exit 1
}

fetch() { # url file
  curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 20 -o "$2" "$1"
}

if command -v sha256sum >/dev/null 2>&1; then
  sha256() { sha256sum "$1" | cut -d' ' -f1; }
else
  sha256() { shasum -a 256 "$1" | cut -d' ' -f1; }
fi

case "${RUNNER_OS:-}" in
  Linux) os=linux ;;
  macOS) os=darwin ;;
  *) fail "Gno publishes binaries for Linux and macOS, not ${RUNNER_OS:-this runner}." ;;
esac
case "${RUNNER_ARCH:-}" in
  X64) arch=amd64 ;;
  ARM64) arch=arm64 ;;
  *) fail "Gno publishes amd64 and arm64 binaries, not ${RUNNER_ARCH:-this runner}." ;;
esac

# latest is the newest vX.Y.Z release that is not a draft or a prerelease.
# GitHub's own "latest" can point at a chain/* release: a chain's genesis,
# sometimes with a testnet build, not a gno release.
if [ "$version" = latest ]; then
  command -v jq >/dev/null 2>&1 ||
    fail "version: latest needs jq on the runner. Pin a release instead, such as v1.9.0."
  api="https://api.github.com/repos/$repo/releases?per_page=100"
  if [ -n "$token" ]; then
    # The token goes in through stdin, so it never shows in the process list.
    releases=$(printf 'header = "Authorization: Bearer %s"\n' "$token" |
      curl -fsSL --retry 3 -K - -H 'Accept: application/vnd.github+json' "$api") ||
      fail "Could not list Gno releases. Pin a release instead, such as v1.9.0."
  else
    releases=$(curl -fsSL --retry 3 -H 'Accept: application/vnd.github+json' "$api") ||
      fail "Could not list Gno releases. Pin a release instead, such as v1.9.0."
  fi
  version=$(printf '%s' "$releases" | jq -r '
    [.[] | select(.draft == false and .prerelease == false) | .tag_name
         | select(test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))]
    | max_by(ltrimstr("v") | split(".") | map(tonumber)) // empty')
  [ -n "$version" ] || fail "Found no Gno release to call latest. Pin a release instead, such as v1.9.0."
fi
case "$version" in [0-9]*) version="v$version" ;; esac
[[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] ||
  fail "version must be a Gno release tag such as v1.9.0, or latest. Got: $version"

want=""
for t in $(printf '%s' "$tools" | tr ',' ' '); do
  case "$t" in
    gno | gnokey | gnodev | gnoland | gnoweb) ;;
    *) fail "Unknown tool '$t'. Choose from gno, gnokey, gnodev, gnoland and gnoweb." ;;
  esac
  case " $want " in *" $t "*) ;; *) want="$want $t" ;; esac
done
[ -n "$want" ] || fail "tools names no binary to install."

# RUNNER_TOOL_CACHE survives between jobs on self-hosted runners, so a second
# job there reuses what the first one verified.
root="${RUNNER_TOOL_CACHE:-$RUNNER_TEMP}/setup-gno/$version/$os-$arch"
bin="$root/bin"
mkdir -p "$bin"
# A run killed before its rename leaves a .gnoroot.* tree or a .<tool>.* file
# behind. Remove those older than an hour: younger ones may be another job's.
find "$root" "$bin" -maxdepth 1 -name '.*.??????' -mmin +60 -exec rm -rf {} + 2>/dev/null || true
work=$(mktemp -d "${RUNNER_TEMP:-/tmp}/setup-gno.XXXXXX")
new="" # being renamed into the tool cache: the trap removes it if this run fails, the find above if it was killed
trap 'rm -rf "$work" ${new:+"$new"}' EXIT

base="https://github.com/$repo/releases/download/$version"
fetch "$base/CHECKSUMS.txt" "$work/CHECKSUMS.txt" ||
  fail "Could not download CHECKSUMS.txt for Gno $version. Is it a published release? See https://github.com/$repo/releases"

for t in $want; do
  asset="${t}_${os}_${arch}"
  sum=$(awk -v n="$asset" '{ f = $2; sub(/^\*/, "", f); sub(/^\.\//, "", f); if (f == n) { print $1; exit } }' "$work/CHECKSUMS.txt")
  [ -n "$sum" ] || fail "Gno $version lists no $asset in CHECKSUMS.txt."
  if [ -x "$bin/$t" ] && [ "$(sha256 "$bin/$t")" = "$sum" ]; then
    echo "$t $version is already here, sha256 $sum"
    continue
  fi
  fetch "$base/$asset" "$work/$asset" || fail "Could not download $asset for Gno $version."
  got=$(sha256 "$work/$asset")
  [ "$got" = "$sum" ] || fail "$asset does not match CHECKSUMS.txt: expected sha256 $sum, got $got."
  # Rename into place, so a job sharing this tool cache never runs a half-written file.
  new=$(mktemp "$bin/.$t.XXXXXX")
  install -m 0755 "$work/$asset" "$new"
  mv -f "$new" "$bin/$t"
  new=""
  echo "Installed $t $version, sha256 $sum"
done

# GNOROOT is the source tree of the same release: gno reads the standard
# libraries from it, gnodev also the examples, gnoland the examples for -lazy.
gnoroot=""
case " $want " in
  *" gno "* | *" gnodev "* | *" gnoland "*)
    gnoroot="$root/gnoroot"
    if [ ! -f "$gnoroot/.setup-gno" ]; then
      fetch "https://github.com/$repo/archive/refs/tags/$version.tar.gz" "$work/src.tar.gz" ||
        fail "Could not download the Gno $version source tree for GNOROOT."
      # Unpack beside GNOROOT and rename it into place: a job sharing this tool
      # cache then never uses, or deletes, a tree another job is still unpacking.
      new=$(mktemp -d "$root/.gnoroot.XXXXXX")
      chmod 755 "$new"
      tar -xzf "$work/src.tar.gz" -C "$new" --strip-components=1
      echo "$version" >"$new/.setup-gno"
      if [ -f "$gnoroot/.setup-gno" ]; then
        rm -rf "$new" # another job finished first
      else
        rm -rf "$gnoroot" # a tree without its marker
        mv "$new" "$gnoroot"
        # If another job renamed its tree in just before, mv put ours inside it.
        nested="$gnoroot/${new##*/}"
        case $nested in */gnoroot/.gnoroot.?*) rm -rf "$nested" ;; esac
      fi
      new=""
    fi
    echo "GNOROOT=$gnoroot" >>"$GITHUB_ENV"
    ;;
esac

echo "$bin" >>"$GITHUB_PATH"
{
  echo "version=$version"
  echo "path=$bin"
  echo "gnoroot=$gnoroot"
} >>"$GITHUB_OUTPUT"

# Show gno lint and gno test errors as annotations on the lines they name.
echo "::add-matcher::$GITHUB_ACTION_PATH/gno-matcher.json"
