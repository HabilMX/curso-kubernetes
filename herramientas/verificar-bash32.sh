#!/usr/bin/env bash
# Comprueba que ningún guion del curso tenga una variable pegada a un carácter que no es ASCII.
#
# Por qué existe: el bash que trae la Mac de fábrica (3.2), con el idioma en UTF-8, lee el
# primer byte de un carácter no ASCII pegado a una variable como parte de su nombre: la
# comilla de «$pod», pero también —, …, é, ñ o ✅. Si el guion trae `set -u`, se detiene con
# «unbound variable»; si no, imprime la variable vacía y un byte roto, sin avisar. El bash de
# Linux y el de Homebrew no tienen ese problema, así que la máquina de CI (Ubuntu) nunca lo
# vería corriendo los guiones: por eso se revisa el TEXTO, no la ejecución.
# Se arregla con llaves: «${pod}».
#
# Revisa los guiones que git conoce: los que terminan en .sh y los que empiezan con un
# shebang de bash o de sh. Las líneas de comentario no cuentan.
#
# Uso:  herramientas/verificar-bash32.sh           → 0 si está limpio, 1 si encuentra alguno
#       herramientas/verificar-bash32.sh --probar  → solo la autoprueba
#
# Trae autoprueba: siembra casos en una carpeta temporal y exige cazarlos. Una puerta que no
# demuestra que detecta no es una puerta.
set -uo pipefail
cd "$(dirname "$0")/.."

# La variable sin llaves seguida de un byte no ASCII (≥ 0x80). Un «\$» escapado no es variable:
# no cuenta. Se busca con LC_ALL=C para que grep vea bytes y no caracteres.
PATRON=$'(^|[^\\\\])\\$[A-Za-z_][A-Za-z0-9_]*[\x80-\xff]'

YO=herramientas/verificar-bash32.sh

es_guion() {   # $1 = archivo
  case "$1" in *.sh) return 0 ;; esac
  local primera; primera="$(head -c 200 "$1" 2>/dev/null | head -1)"
  case "$primera" in '#!'*bash*|'#!'*/sh|'#!'*/sh' '*) return 0 ;; esac
  return 1
}

buscar() {   # lee rutas por la entrada; imprime archivo:línea de cada caso
  local f
  while IFS= read -r f; do
    [ "$f" = "$YO" ] && continue               # sus casos sembrados son texto entre comillas simples
    [ -f "$f" ] && es_guion "$f" || continue
    LC_ALL=C grep -nE "$PATRON" "$f" | LC_ALL=C grep -vE '^[0-9]+:[[:space:]]*#' | sed "s|^|$f:|"
    [ "${PIPESTATUS[0]}" -le 1 ] || { echo "❌ la búsqueda no se pudo hacer en $f" >&2; return 2; }
  done
  return 0
}

autoprueba() {
  local t c hallado; t="$(mktemp -d)"
  for c in '»' '—' '…' 'é' '✅'; do           # cada uno truena en bash 3.2 (medido)
    printf '%s\n' '#!/usr/bin/env bash' 'set -u' 'p=a' "echo \"hay \$p$c\"" > "$t/guion"
    hallado="$(echo "$t/guion" | buscar)" || { rm -rf "$t"; return 1; }
    [ -n "$hallado" ] || { rm -rf "$t"; echo "❌ autoprueba: no cacé \$p$c" >&2; return 1; }
  done
  printf '%s\n' '#!/usr/bin/env bash' 'p=a' 'echo "hay «${p}»"' '# en un comentario «$p» no cuenta' 'echo "escapado «\\$p»"' > "$t/guion"
  hallado="$(echo "$t/guion" | buscar)" || { rm -rf "$t"; return 1; }
  [ -z "$hallado" ] || { rm -rf "$t"; echo "❌ autoprueba: marqué «\${p}» o un comentario: esta puerta no sirve" >&2; return 1; }
  printf '%s\n' 'p=a' 'echo "hay «$p»"' > "$t/sin-shebang.txt"
  hallado="$(echo "$t/sin-shebang.txt" | buscar)" || { rm -rf "$t"; return 1; }
  [ -z "$hallado" ] || { rm -rf "$t"; echo "❌ autoprueba: revisé un archivo que no es guion" >&2; return 1; }
  rm -rf "$t"
  echo "✅ autoprueba: caza «\$p» con cinco caracteres y deja pasar «\${p}», «\\\$p», los comentarios y lo que no es guion"
}

autoprueba || exit 1
[ "${1:-}" = "--probar" ] && exit 0

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "❌ no estoy en un repo de git: no sé qué guiones revisar" >&2; exit 1; }
total="$(git ls-files | wc -l | tr -d ' ')"
[ "$total" -gt 0 ] || { echo "❌ git no lista ningún archivo: no revisé nada" >&2; exit 1; }
casos="$(git ls-files | buscar)" || exit 1
if [ -n "$casos" ]; then
  echo "❌ variables pegadas a un carácter no ASCII (con el bash de la Mac fallan):"
  echo "$casos" | sed 's/^/   /'
  echo "   Arréglalo con llaves: «\${variable}»."
  exit 1
fi
echo "✅ ningún guion tiene una variable pegada a un carácter no ASCII ($total archivos revisados)"
