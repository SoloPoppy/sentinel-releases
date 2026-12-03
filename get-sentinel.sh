#!/usr/bin/env bash
# One-line installer for the latest Sentinel release:
#
#   curl -fsSL https://raw.githubusercontent.com/SoloPoppy/sentinel-releases/main/get-sentinel.sh | bash
#
# Canonical source lives in the (private) sentinel repo at
# scripts/get-sentinel.sh; a copy is published to the public
# sentinel-releases repo so the one-liner works unauthenticated.
# scripts/publish_bootstrap.sh pushes this file there after changes.
#
# Downloads the newest release tarball, verifies its SHA256 against the
# published checksum, and runs the install.sh embedded in the bundle.
# Safe to re-run: it reinstalls/repairs the current version in place.
# No root required; everything lands under ~/.local like the in-app
# updater. After this, Sentinel keeps itself up to date.
set -euo pipefail

OWNER="${SENTINEL_RELEASE_OWNER:-SoloPoppy}"
REPO="${SENTINEL_RELEASE_REPO:-sentinel-releases}"
API_URL="https://api.github.com/repos/${OWNER}/${REPO}/releases/latest"
ARCH="$(uname -m)"

die() { echo "ERROR: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "required tool missing: $1"; }

need curl
need tar
need sha256sum
need grep
need awk

echo "Looking up the latest Sentinel release..."
release_json="$(curl -fsSL -H 'Accept: application/vnd.github+json' "${API_URL}")" \
    || die "could not reach the GitHub releases API"

tag="$(printf '%s' "${release_json}" \
    | grep -oE '"tag_name": *"[^"]+"' | head -n1 \
    | sed 's/.*"\(v[^"]*\)"/\1/')"

urls="$(printf '%s' "${release_json}" \
    | grep -oE '"browser_download_url": *"[^"]+"' \
    | sed 's/.*"\(https[^"]*\)"/\1/')"
archive_url="$(printf '%s\n' "${urls}" \
    | grep -E "/Sentinel-[0-9][0-9.]*-linux-${ARCH}\.tar\.gz$" | head -n1 || true)"
checksum_url="$(printf '%s\n' "${urls}" \
    | grep -E "/Sentinel-[0-9][0-9.]*-linux-${ARCH}\.sha256$" | head -n1 || true)"

[[ -n "${archive_url}" ]] \
    || die "no Sentinel linux-${ARCH} package in the latest release (${tag:-unknown})"

workdir="$(mktemp -d "${TMPDIR:-/tmp}/sentinel-install-XXXXXX")"
trap 'rm -rf "${workdir}"' EXIT

archive="${workdir}/$(basename "${archive_url}")"
echo "Downloading $(basename "${archive_url}") (${tag:-latest})..."
curl -fL --progress-bar -o "${archive}" "${archive_url}"

if [[ -n "${checksum_url}" ]]; then
    # The checksum file's path column reflects the build machine; only
    # the hash field is meaningful here.
    expected="$(curl -fsSL "${checksum_url}" | awk '{print $1; exit}')"
    actual="$(sha256sum "${archive}" | awk '{print $1}')"
    [[ "${expected}" == "${actual}" ]] \
        || die "checksum verification failed for $(basename "${archive_url}")"
    echo "Checksum verified."
else
    echo "Warning: no checksum published for this release; installing unverified."
fi

tar -xzf "${archive}" -C "${workdir}"
installer="$(find "${workdir}" -mindepth 2 -maxdepth 2 -name install.sh | head -n1 || true)"
[[ -n "${installer}" ]] \
    || die "no install.sh inside the release bundle (release predates 1.0.10?)"

bash "${installer}"
