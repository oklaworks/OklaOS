#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
errors=0
report() { echo "ERRO: $*" >&2; errors=$((errors+1)); }
for path in README.md config/bootstrap config/binary config/chroot config/package-lists/live.list.chroot config/includes.chroot/etc/os-release config/includes.chroot/etc/xdg/openbox/menu.xml scripts/build.sh; do
  [[ -s "$path" ]] || report "Arquivo ausente/vazio: $path"
done
for path in scripts/*.sh; do bash -n "$path" || report "Bash inválido: $path"; done
for path in config/hooks/{live,normal}/*.hook.chroot; do
  # live-build stores many stock hooks as symlinks into /usr/share/live-build.
  # Their targets may be absent on the CI runner before live-build is installed.
  if [[ -L "$path" ]]; then
    [[ -n "$(readlink "$path")" ]] || report "Symlink sem destino: $path"
    continue
  fi
  sh -n "$path" || report "Hook inválido: $path"
done
if [[ -f config/package-lists/live.list.chroot ]]; then
  duplicates="$(grep -vE '^[[:space:]]*(#|$)' config/package-lists/live.list.chroot | sort | uniq -d)"
  [[ -z "$duplicates" ]] || report "Pacotes duplicados: $duplicates"
  grep -Fxq cbpp-metapackage config/package-lists/live.list.chroot && report 'Metapacote CBPP legado.'
fi
if [[ -f config/chroot ]]; then
  grep -Eq '^LB_LINUX_PACKAGES="linux-image-[0-9]' config/chroot && report 'Kernel fixado numericamente.'
fi
for path in config/archives/cbpp.list.chroot config/archives/cbpp.list.binary config/hooks/live/0990-sources-fix.hook.chroot config/hooks/normal/0990-sources-fix.hook.chroot config/hooks/live/0900-tap-to-click.hook.chroot config/hooks/normal/0900-tap-to-click.hook.chroot; do
  [[ ! -e "$path" ]] || report "Hook ou dependência legada: $path"
done
if command -v python3 >/dev/null; then
  python3 - <<'PY' || errors=$((errors+1))
import sys, xml.etree.ElementTree as ET
try:
    ET.parse('config/includes.chroot/etc/xdg/openbox/menu.xml')
    print('XML Openbox: válido')
except (ET.ParseError, OSError) as exc:
    print(f'ERRO: XML: {exc}', file=sys.stderr)
    sys.exit(1)
PY
else
  report 'Python 3 necessário para verificar XML.'
fi
(( errors == 0 )) || { echo "$errors falhas." >&2; exit 1; }
echo 'Validação estática aprovada. Build e boot não testados.'
