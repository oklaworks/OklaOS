#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
usage() { echo 'Uso: sudo bash scripts/build.sh [--clean]'; }
die() { echo "ERRO: $*" >&2; exit 1; }
case "${1:-}" in --help|-h) usage; exit 0;; ''|--clean) ;; *) usage >&2; exit 2;; esac
(( $# <= 1 )) || { usage >&2; exit 2; }
(( EUID == 0 )) || die 'Execute com sudo.'
[[ "$(dpkg --print-architecture)" == amd64 ]] || die 'Host amd64 obrigatório.'
for cmd in lb debootstrap mksquashfs xorriso sha256sum flock tee python3; do command -v "$cmd" >/dev/null || die "Dependência ausente: $cmd"; done
mkdir -p out/logs
exec 9>out/.build.lock
flock -n 9 || die 'Já existe um build neste diretório.'
LOG="out/logs/build-$(date -u +%Y%m%dT%H%M%SZ)-$$.log"
exec > >(tee -a "$LOG") 2>&1
trap 's=$?; echo "Falha ($s), linha $LINENO. Log: $LOG" >&2' ERR
bash scripts/validate.sh
if [[ "${1:-}" == --clean ]]; then
  lb clean --purge
  rm -f -- live-image-*.hybrid.iso live-image-*.hybrid.iso.sha256
else
  compgen -G 'live-image-*.hybrid.iso' >/dev/null && die 'ISO antiga detectada. Use --clean.'
fi
mkdir -p .build
: > .build/config
MARKER="out/.build-start-$$"
touch "$MARKER"
trap 'rm -f -- "$MARKER"' EXIT
lb build
shopt -s nullglob
images=(live-image-*.hybrid.iso)
(( ${#images[@]} == 1 )) || die 'Esperada exatamente uma ISO.'
[[ "${images[0]}" -nt "$MARKER" && -s "${images[0]}" ]] || die 'ISO nova ausente ou vazia.'
sha256sum "${images[0]}" > "${images[0]}.sha256"
printf 'ISO: %s\nLog: %s\n' "${images[0]}" "$LOG"
