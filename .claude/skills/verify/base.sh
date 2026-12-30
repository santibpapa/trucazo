#!/usr/bin/env bash
# Arma una base de prueba vacía en esta máquina y corre las pruebas SQL del CI,
# cada una en su propia copia y de a cuatro. Al terminar borra todo.
#   .claude/skills/verify/base.sh                              # todas
#   .claude/skills/verify/base.sh supabase/tests/temporadas.sql  # sólo esas
# Nunca se conecta a producción: usa un PostgreSQL propio, sin red.
set -euo pipefail
cd "$(dirname "$0")/../../.."
bin="$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1)"
export dir; dir="$(mktemp -d /tmp/trucazo-base-XXXXXX)"
como=(); [ "$(id -u)" = 0 ] && { chown postgres "$dir"; como=(setpriv --reuid=postgres --regid=postgres --init-groups); }
unset PGHOSTADDR PGSERVICE PGPASSWORD DATABASE_URL
export PGHOST="$dir" PGPORT=5432 PGUSER=postgres PGDATABASE=postgres
trap '"${como[@]}" "$bin/pg_ctl" -D "$dir/datos" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$dir"' EXIT
"${como[@]}" "$bin/initdb" -D "$dir/datos" -A trust -U postgres -E UTF8 --locale=C.UTF-8 >/dev/null
"${como[@]}" "$bin/pg_ctl" -D "$dir/datos" -l "$dir/registro" -w \
  -o "-k $dir -p 5432 -c listen_addresses='' -c fsync=off" start >/dev/null
createdb trucazo
PGDATABASE=trucazo scripts/rebuild-db.sh >"$dir/armado" 2>&1 || { tail -20 "$dir/armado"; exit 1; }
echo "Base reconstruida."

una() {
  local copia salida; copia="t_$(basename "$1" | tr '.' '_')"; salida="$dir/$copia.txt"
  if createdb -T trucazo "$copia" >"$salida" 2>&1 && case "$1" in
    *.sh) PGDATABASE="$copia" bash "$1" ;;
    *) psql -d "$copia" -v ON_ERROR_STOP=1 --quiet -f "$1" ;;
  esac >"$salida" 2>&1; then echo "OK     $1"
  elif grep -q 'could not access file "safeupdate"' "$salida"; then echo "SALTEO $1 (necesita safeupdate: corre sólo en GitHub)"
  else echo "FALLA  $1"; grep -m3 -iE 'error' "$salida" | sed 's/^/         /'; return 1; fi
}
export -f una
if [ $# -gt 0 ]; then pruebas=("$@")
else mapfile -t pruebas < <(grep -oE 'supabase/tests/[a-z0-9_]+\.(sql|sh)' .github/workflows/ci.yml | sort -u); fi
printf '%s\0' "${pruebas[@]}" | xargs -0 -P4 -I{} bash -c 'una "$1"' _ {}
