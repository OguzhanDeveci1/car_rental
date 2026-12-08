#!/usr/bin/env bash
# =============================================================
# Araç Kiralama Sistemi — Index önce/sonra performans ölçümü (İster 5)
#
# 1) sql/07_indexler.sql'deki index'leri siler, VACUUM ANALYZE çalıştırır,
#    perf/sorgular.sql'deki her sorguyu ölçer  → perf/sonuclar/once/
# 2) sql/07_indexler.sql'i çalıştırır (index'ler + ANALYZE), aynı
#    sorguları yeniden ölçer                   → perf/sonuclar/sonra/
# 3) Karşılaştırma tablosunu yazar             → perf/sonuclar/ozet.md
#
# Her sorgu EXPLAIN (ANALYZE, BUFFERS) ile 5 kez çalışır (her biri
# BEGIN ... ROLLBACK içinde). Execution Time değerlerinin ortancası alınır;
# kaydedilen plan, ortanca süreyi veren çalıştırmanın planıdır.
#
# Veri silinmez; yalnızca 07'nin index'leri silinip yeniden oluşturulur.
# Ölçüm bittiğinde veritabanı 07 kurulmuş haliyle kalır.
#
# Kullanım (Git Bash):  ./perf/olcum.sh
# Ön koşul: veritabanı kurulu (./kur.sh) ve 'db' container'ı çalışıyor.
# =============================================================
set -euo pipefail
cd "$(dirname "$0")/.."

TEKRAR=5
SORGU_DOSYASI="perf/sorgular.sql"
INDEX_DOSYASI="07_indexler.sql"
CIKTI="perf/sonuclar"

# ---- .env oku (kur.sh ile aynı mantık) ----
if [[ ! -f .env ]]; then
  echo "HATA: .env bulunamadı. Önce: cp .env.example .env" >&2
  exit 1
fi
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%$'\r'}"
  [[ -z "$line" || "$line" == \#* || "$line" != *=* ]] && continue
  key="${line%%=*}"; val="${line#*=}"
  val="${val%\"}"; val="${val#\"}"
  export "$key=$val"
done < .env
: "${POSTGRES_USER:?.env içinde POSTGRES_USER yok}"
DB="${POSTGRES_DB:-arac_kiralama}"
MODE="${PSQL_MODE:-docker}"

export PGCLIENTENCODING=UTF8
if [[ "$MODE" == "docker" ]]; then
  export MSYS_NO_PATHCONV=1
  psql_cmd=(docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$DB")
  sql_dir="/sql"
elif [[ "$MODE" == "local" ]]; then
  export PGPASSWORD="${POSTGRES_PASSWORD:-}"
  psql_cmd=(psql -X -q -v ON_ERROR_STOP=1 -h "${POSTGRES_HOST:-localhost}"
            -p "${POSTGRES_PORT:-5432}" -U "$POSTGRES_USER" -d "$DB")
  sql_dir="sql"
else
  echo "HATA: PSQL_MODE 'docker' ya da 'local' olmalı (şu an: $MODE)." >&2
  exit 1
fi

# ---- Ön koşul: veri var mı? ----
adet=$("${psql_cmd[@]}" -A -t -c "SELECT count(*) FROM kiralama" 2>/dev/null || echo 0)
if [[ "${adet//[^0-9]/}" == "" || "${adet//[^0-9]/}" -lt 1000 ]]; then
  echo "HATA: kiralama tablosu boş ya da veritabanı kurulu değil. Önce: ./kur.sh" >&2
  exit 1
fi

# ---- Sorguları ve index adlarını oku ----
mapfile -t SORGULAR < <(sed -n 's/^-- @@ \([a-z0-9_]*\) |.*/\1/p' "$SORGU_DOSYASI")
mapfile -t INDEXLER < <(sed -n 's/^CREATE INDEX \([a-z0-9_]*\) .*/\1/p' "sql/$INDEX_DOSYASI")
hazirlik=$(awk '/^-- @@ /{exit} {print}' "$SORGU_DOSYASI")

gecici=$(mktemp -d)
trap 'rm -rf "$gecici"' EXIT

# Bir sorgunun açıklaması
aciklama() { sed -n "s/^-- @@ $1 | \(.*\)/\1/p" "$SORGU_DOSYASI"; }

# ---- Bir aşamanın (once/sonra) tüm sorgularını ölç ----
olc() {
  local asama="$1" klasor="$CIKTI/$1"
  rm -rf "$klasor"; mkdir -p "$klasor"
  : > "$klasor/sureler.csv"
  echo "sorgu;calistirma_ms;ortanca_ms" > "$klasor/sureler.csv"

  for id in "${SORGULAR[@]}"; do
    local sorgu sql="$gecici/$id.sql" ham="$gecici/$id.out"
    sorgu=$(awk -v id="$id" '/^-- @@ /{p = ($3 == id)} p' "$SORGU_DOSYASI")
    {
      printf '%s\n' "$hazirlik"
      for ((i = 1; i <= TEKRAR; i++)); do
        printf '\\echo @@CALISTIRMA %d\nBEGIN;\nEXPLAIN (ANALYZE, BUFFERS)\n%s\nROLLBACK;\n' "$i" "$sorgu"
        # Yazma testleri ROLLBACK edilse de tabloda ölü satır bırakır; temizlenmezse
        # sonraki çalıştırmalar ve okuma sorguları şişmiş tabloyu ölçer.
        if [[ "$id" == w* ]]; then printf 'VACUUM kiralama, odeme;\n'; fi
      done
    } > "$sql"
    "${psql_cmd[@]}" -A -t < "$sql" > "$ham"

    # Süreler, ortanca ve ortanca çalıştırmanın planı
    local sureler ortanca_no ortanca
    sureler=$(awk '/^Execution Time:/{print $3}' "$ham")
    ortanca_no=$(awk '/^@@CALISTIRMA/{n=$2} /^Execution Time:/{print $3, n}' "$ham" \
                 | sort -n | awk -v m=$(( (TEKRAR + 1) / 2 )) 'NR==m{print $2}')
    ortanca=$(awk '/^Execution Time:/{print $3}' "$ham" | sort -n | awk -v m=$(( (TEKRAR + 1) / 2 )) 'NR==m')
    {
      echo "-- $id: $(aciklama "$id")"
      echo "-- Aşama: $asama · $TEKRAR çalıştırma (ms): $(echo $sureler | tr ' ' ',') · ortanca: $ortanca ms (çalıştırma $ortanca_no)"
      echo "-- Ölçüm zamanı: $(date '+%Y-%m-%d %H:%M')"
      echo
      echo "$sorgu"
      echo
      echo "-- EXPLAIN (ANALYZE, BUFFERS) — ortanca çalıştırma:"
      awk -v n="$ortanca_no" '/^@@CALISTIRMA/{p = ($2 == n); next} p' "$ham"
    } > "$klasor/$id.txt"
    echo "$id;$(echo $sureler | tr ' ' ',');$ortanca" >> "$klasor/sureler.csv"
    printf '   %-22s ortanca %10s ms   (%s)\n' "$id" "$ortanca" "$(echo $sureler | tr ' ' ',')"
  done
}

# Plandan özet bilgiler
plan_dugumleri() {  # tarama düğümleri: "Seq Scan on kiralama k" vb.
  grep -oE '(Parallel )?(Seq Scan|Index Only Scan|Index Scan Backward|Index Scan|Bitmap Heap Scan|Bitmap Index Scan) (on|using) [a-z_]+( using [a-z_]+)?( on [a-z_]+)?' "$1" \
    | sed -E 's/ on ([a-z_]+) using / using /' | sort | uniq | paste -sd ';' | sed 's/;/; /g'
}
kok_buffer() {      # kök düğümün okuduğu sayfa sayısı (shared hit + read)
  awk '/Buffers: shared/{ s=0; for (i=1;i<=NF;i++) if ($i ~ /^(hit|read)=/) { split($i,a,"="); s+=a[2] } print s; exit }' "$1"
}

# =============================================================
echo "==> 1/3 Index'siz ölçüm (07'nin ${#INDEXLER[@]} index'i siliniyor)"
{
  for ix in "${INDEXLER[@]}"; do echo "DROP INDEX IF EXISTS $ix;"; done
  echo "VACUUM ANALYZE;"
} | "${psql_cmd[@]}"
olc once

echo "==> 2/3 Index'ler oluşturuluyor (sql/$INDEX_DOSYASI) ve yeniden ölçülüyor"
"${psql_cmd[@]}" -f "$sql_dir/$INDEX_DOSYASI"
"${psql_cmd[@]}" -c "VACUUM ANALYZE;"
olc sonra

echo "==> 3/3 Özet yazılıyor ($CIKTI/ozet.md)"
{
  echo "# Ölçüm özeti"
  echo
  echo "Otomatik üretildi: \`perf/olcum.sh\` · $(date '+%Y-%m-%d %H:%M') · her sorgu $TEKRAR kez, ortanca Execution Time."
  echo "Buffer = kök düğümün okuduğu 8 kB'lık sayfa sayısı (shared hit + read)."
  echo
  echo "| Sorgu | Önce (ms) | Sonra (ms) | Hızlanma | Önce buffer | Sonra buffer | Önce tarama | Sonra tarama |"
  echo "|---|---:|---:|---:|---:|---:|---|---|"
  for id in "${SORGULAR[@]}"; do
    o=$(awk -F';' -v id="$id" '$1==id{print $3}' "$CIKTI/once/sureler.csv")
    s=$(awk -F';' -v id="$id" '$1==id{print $3}' "$CIKTI/sonra/sureler.csv")
    oran=$(awk -v o="$o" -v s="$s" 'BEGIN{ if (s > 0) printf "%.1fx", o / s; else print "-" }')
    echo "| \`$id\` | $o | $s | $oran | $(kok_buffer "$CIKTI/once/$id.txt") | $(kok_buffer "$CIKTI/sonra/$id.txt") | $(plan_dugumleri "$CIKTI/once/$id.txt") | $(plan_dugumleri "$CIKTI/sonra/$id.txt") |"
  done
  echo
  echo "## Index boyutları"
  echo
  echo "| Index | Tablo | Boyut |"
  echo "|---|---|---:|"
  "${psql_cmd[@]}" -A -t -F '|' -c "
    SELECT '\`' || i.indexrelname || '\`', i.relname, pg_size_pretty(pg_relation_size(i.indexrelid))
    FROM pg_stat_user_indexes i
    WHERE i.indexrelname IN ($(printf "'%s'," "${INDEXLER[@]}" | sed 's/,$//'))
    ORDER BY i.relname, i.indexrelname" | sed 's/^/| /; s/$/ |/'
} > "$CIKTI/ozet.md"

cat "$CIKTI/ozet.md"
echo "==> Tamamlandı. Planlar: $CIKTI/once/, $CIKTI/sonra/"
