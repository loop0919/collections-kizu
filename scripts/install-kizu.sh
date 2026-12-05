#!/usr/bin/env bash
set -euo pipefail

version="v0.23.0"
sha256="96096f18499c010cabd0642f8bc51871e7907ad5b73ffcaa2616f7ae69bc0566"
url="https://github.com/kizu-lang/kizu/releases/download/${version}/kizu-${version}-linux-amd64.tar.gz"
dest="${HOME}/.local/opt/kizu-${version}"

if [ -x "${dest}/bin/kizu" ]; then
    exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
curl -fsSL "${url}" -o "${tmp}/kizu.tar.gz"
echo "${sha256}  ${tmp}/kizu.tar.gz" | sha256sum --check --status
mkdir -p "${tmp}/x"
tar -xzf "${tmp}/kizu.tar.gz" -C "${tmp}/x"
mkdir -p "$(dirname "${dest}")"
top="${tmp}/x"
if [ ! -d "${top}/bin" ] && [ "$(ls "${top}" | wc -l)" = 1 ]; then
    top="${top}/$(ls "${top}")"
fi
mv "${top}" "${dest}"
