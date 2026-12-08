#!/usr/bin/env bash
# =============================================================
# Araç Kiralama Sistemi — Kurulum betiği
# public şemasını sıfırlar, sql/ dosyalarını numara sırasıyla çalıştırır.
#
# Kullanım:
#   ./kur.sh        -> tüm dosyalar
#   ./kur.sh 03     -> 01, 02, 03
# =============================================================
set -euo pipefail
cd "$(dirname "$0")"

# ---- .env oku (CRLF satır sonlarına dayanıklı) ----
if [[ ! -f .env ]]; then
  echo "HATA: .env bulunamadı. Önce: cp .env.example .env" >&2
  exit 1
fi
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%$'\r'}"
  [[ -z "$line" || "$line" == \#* || "$line" != *=* ]] && continue
  key="${line%%=*}"
  val="${line#*=}"
  val="${val%\"}"; val="${val#\"}"
  export "$key=$val"
done < .env

: "${POSTGRES_USER:?.env içinde POSTGRES_USER yok}"
: "${POSTGRES_PASSWORD:?.env içinde POSTGRES_PASSWORD yok}"
DB="${POSTGRES_DB:-arac_kiralama}"
MODE="${PSQL_MODE:-docker}"

# ---- Parametre: hangi dosyaya kadar ----
LIMIT=""
if [[ $# -gt 0 ]]; then
  if [[ ! "$1" =~ ^[0-9]+$ ]]; then
    echo "HATA: Parametre bir dosya numarası olmalı (örn: 03)." >&2
    exit 1
  fi
  LIMIT=$((10#$1))
fi

# ---- Çalıştırılacak dosyalar ----
shopt -s nullglob
files=()
found_limit=0
for f in sql/[0-9][0-9]_*.sql; do
  base="$(basename "$f")"
  num=$((10#${base%%_*}))
  if [[ -n "$LIMIT" ]]; then
    (( num > LIMIT )) && continue
    (( num == LIMIT )) && found_limit=1
  fi
  files+=("$base")
done
if [[ ${#files[@]} -eq 0 ]]; then
  echo "HATA: Çalıştırılacak SQL dosyası bulunamadı." >&2
  exit 1
fi
if [[ -n "$LIMIT" && $found_limit -eq 0 ]]; then
  printf 'HATA: %02d numaralı dosya yok.\n' "$LIMIT" >&2
  exit 1
fi

# ---- psql komutu ----
export PGCLIENTENCODING=UTF8
if [[ "$MODE" == "docker" ]]; then
  export MSYS_NO_PATHCONV=1   # Git Bash'in /sql/... yolunu Windows yoluna çevirmesini engeller
  if ! docker compose ps --status running --services 2>/dev/null | grep -qx db; then
    echo "HATA: 'db' container'ı çalışmıyor. Önce: docker compose up -d" >&2
    exit 1
  fi
  psql_cmd=(docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$DB")
  sql_dir="/sql"
elif [[ "$MODE" == "local" ]]; then
  export PGPASSWORD="$POSTGRES_PASSWORD"
  psql_cmd=(psql -X -q -v ON_ERROR_STOP=1
            -h "${POSTGRES_HOST:-localhost}" -p "${POSTGRES_PORT:-5432}"
            -U "$POSTGRES_USER" -d "$DB")
  sql_dir="sql"
else
  echo "HATA: PSQL_MODE 'docker' ya da 'local' olmalı (şu an: $MODE)." >&2
  exit 1
fi
# Demo kullanıcı şifresi (08). .env'de yoksa 08'deki geliştirme varsayılanı kullanılır.
if [[ -n "${DEMO_SIFRE:-}" ]]; then
  psql_cmd+=(-v "demo_sifre=$DEMO_SIFRE")
fi

# ---- 1) public şemasını sıfırla ----
echo "==> public şeması sıfırlanıyor ($DB)"
if ! "${psql_cmd[@]}" -c "SET client_min_messages = warning;
                         DROP SCHEMA IF EXISTS public CASCADE;
                         CREATE SCHEMA public AUTHORIZATION pg_database_owner;
                         GRANT USAGE ON SCHEMA public TO PUBLIC;"; then
  echo "HATA: public şeması sıfırlanamadı." >&2
  exit 1
fi

# ---- 2) SQL dosyalarını sırayla çalıştır ----
for base in "${files[@]}"; do
  echo "==> $base"
  if ! "${psql_cmd[@]}" -f "$sql_dir/$base"; then
    echo "" >&2
    echo "HATA: sql/$base dosyasında hata oluştu, kurulum durduruldu." >&2
    exit 1
  fi
done

echo "==> Tamamlandı: ${#files[@]} dosya çalıştırıldı."
