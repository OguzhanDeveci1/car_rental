#!/usr/bin/env bash
# =============================================================
# Araç Kiralama Sistemi — Yetki, maskeleme ve RLS testleri (sql/08)
#
# Her demo kullanıcıyla ŞİFRE İLE bağlanır (docker modunda container'ın ağ
# adresi üzerinden; orada scram-sha-256 doğrulaması geçerlidir) ve
# beklenen izin/ret davranışını kontrol eder.
#
#   IZIN : komut hatasız çalışmalı ve çıktı beklenen deseni içermeli
#   RED  : komut hata vermeli ve hata mesajı beklenen deseni içermeli
#
# Yazma denemeleri BEGIN ... ROLLBACK içindedir; veritabanında iz kalmaz.
# Çıktılar:
#   tests/sonuclar/yetki_testleri.txt  (her testin komutu ve tam çıktısı)
#   tests/sonuclar/yetki_ozet.md       (özet tablo)
#
# Kullanım (Git Bash): ./tests/yetki_testleri.sh
# Ön koşul: ./kur.sh ile tam kurulum (08 dahil).
# =============================================================
set -uo pipefail
cd "$(dirname "$0")/.."

# ---- .env oku (kur.sh ile aynı mantık) ----
if [[ ! -f .env ]]; then echo "HATA: .env bulunamadı." >&2; exit 1; fi
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%$'\r'}"
  [[ -z "$line" || "$line" == \#* || "$line" != *=* ]] && continue
  key="${line%%=*}"; val="${line#*=}"; val="${val%\"}"; val="${val#\"}"
  export "$key=$val"
done < .env
DB="${POSTGRES_DB:-arac_kiralama}"
MODE="${PSQL_MODE:-docker}"
SIFRE="${DEMO_SIFRE:-gelistirme}"     # 08'deki geliştirme varsayılanı ile aynı
export PGCLIENTENCODING=UTF8 MSYS_NO_PATHCONV=1

DETAY="tests/sonuclar/yetki_testleri.txt"
OZET="tests/sonuclar/yetki_ozet.md"
mkdir -p tests/sonuclar

# Yönetici (kurulum) bağlantısı: test verisini seçmek için
admin_psql() {
  if [[ "$MODE" == "docker" ]]; then
    docker compose exec -T db psql -X -q -A -t -U "$POSTGRES_USER" -d "$DB" "$@"
  else
    PGPASSWORD="$POSTGRES_PASSWORD" psql -X -q -A -t -h "${POSTGRES_HOST:-localhost}" \
      -p "${POSTGRES_PORT:-5432}" -U "$POSTGRES_USER" -d "$DB" "$@"
  fi
}

# Demo kullanıcı bağlantısı (şifreli). SQL stdin'den okunur.
kullanici_psql() {
  local kullanici="$1"
  if [[ "$MODE" == "docker" ]]; then
    docker compose exec -T -e PGPASSWORD="$SIFRE" db sh -c \
      'psql -h "$(hostname -i | cut -d" " -f1)" -U "$1" -d "$2" -X -q -A -t -v ON_ERROR_STOP=1' \
      sh "$kullanici" "$DB"
  else
    PGPASSWORD="$SIFRE" psql -h "${POSTGRES_HOST:-localhost}" -p "${POSTGRES_PORT:-5432}" \
      -U "$kullanici" -d "$DB" -X -q -A -t -v ON_ERROR_STOP=1
  fi
}

# ---- Test verisi (kurulum kullanıcısıyla seçilir) ----
read -r PERSONEL_IST PERSONEL_ANK <<< "$(admin_psql -F ' ' -c "
  SELECT (SELECT personel_id FROM personel WHERE db_kullanici = 'personel_ist'),
         (SELECT personel_id FROM personel WHERE db_kullanici = 'personel_ank')")"
musait_arac() {  # şubede bugün + 3 gün müsait ilk araç
  admin_psql -c "SELECT arac_id FROM arac WHERE sube_id = $1 AND durum = 'musait'
                 AND fn_arac_musait_mi(arac_id, current_date, current_date + 3)
                 ORDER BY arac_id LIMIT 1"
}
IST_ARAC=$(musait_arac 1)
ANK_ARAC=$(musait_arac 2)
MUSTERI=$(admin_psql -c "SELECT musteri_id FROM musteri
  WHERE dogum_tarihi <= current_date - INTERVAL '30 years'
    AND ehliyet_tarihi <= current_date - INTERVAL '5 years' ORDER BY musteri_id LIMIT 1")
ANK_KIRALAMA=$(admin_psql -c "SELECT k.kiralama_id FROM kiralama k JOIN arac a USING (arac_id)
  WHERE a.sube_id = 2 AND k.durum = 'aktif' AND k.baslangic <= current_date ORDER BY 1 LIMIT 1")
ANK_KM=$(admin_psql -c "SELECT baslangic_km + 100 FROM kiralama WHERE kiralama_id = $ANK_KIRALAMA")
TOPLAM_KIRALAMA=$(admin_psql -c "SELECT count(*) FROM kiralama")

# ---- Test çalıştırıcı ----
SAYI=0; BASARILI=0
: > "$DETAY"
OZET_SATIRLARI=""

# kontrol <kullanıcı> <test> <IZIN|RED> <beklenen desen (grep -E)> <sql>
kontrol() {
  local kullanici="$1" test="$2" beklenen="$3" desen="$4" sql="$5"
  local cikti kod sonuc gorunen
  cikti=$(printf '%s\n' "$sql" | kullanici_psql "$kullanici" 2>&1); kod=$?
  if [[ "$beklenen" == "IZIN" ]]; then
    [[ $kod -eq 0 ]] && grep -qE "$desen" <<< "$cikti" && sonuc="OK" || sonuc="HATA"
  else
    [[ $kod -ne 0 ]] && grep -qE "$desen" <<< "$cikti" && sonuc="OK" || sonuc="HATA"
  fi
  SAYI=$((SAYI + 1)); [[ "$sonuc" == "OK" ]] && BASARILI=$((BASARILI + 1))

  # Özette gösterilecek kısa çıktı: hata satırı ya da ilk sonuç satırı
  gorunen=$(grep -m1 -E '^(psql:.*)?ERROR:' <<< "$cikti" | sed -E 's/^psql:[^:]*:[0-9]+: //; s/^ERROR: +//')
  [[ -z "$gorunen" ]] && gorunen=$(grep -vE '^(NOTICE|BEGIN|ROLLBACK)' <<< "$cikti" | grep -m1 -v '^$')
  gorunen=$(cut -c1-110 <<< "$gorunen" | sed 's/|/\\|/g')

  printf '%-5s %-13s %s\n' "$sonuc" "$kullanici" "$test"
  {
    echo "=== [$sonuc] $kullanici — $test (beklenen: $beklenen, desen: $desen)"
    echo "$sql" | sed 's/^/  SQL> /'
    echo "$cikti" | sed 's/^/  | /'
    echo
  } >> "$DETAY"
  OZET_SATIRLARI+="| \`$kullanici\` | $test | $beklenen | $gorunen | $sonuc |"$'\n'
}

echo "Test verisi: İstanbul aracı=$IST_ARAC, Ankara aracı=$ANK_ARAC, müşteri=$MUSTERI, Ankara aktif kiralaması=$ANK_KIRALAMA"
echo

# Şube listesini ve kayıt sayısını tek satırda veren yardımcı sorgu
subeler() { echo "SELECT 'subeler=' || coalesce(string_agg(DISTINCT sube_id::text, ',' ORDER BY sube_id::text), '-') || ' kayit=' || count(*) FROM $1;"; }

# Yeni müşteri (ROLLBACK ile geri alınır): 10 yıllık ehliyetli, 35 yaşında
YENI_MUSTERI="'19999999970', 'Test', 'Musteri', (current_date - INTERVAL '35 years')::date, '05320000000', 'TEST-YETKI', (current_date - INTERVAL '10 years')::date, NULL, NULL"

# ---------------- personel_ist ----------------
kontrol personel_ist "musteri tablosu doğrudan" RED "permission denied for table musteri" \
  "SELECT * FROM musteri LIMIT 1;"
kontrol personel_ist "v_musteri_maskeli: maskeli veri" IZIN '^[0-9]+\|[0-9]{3}\*+[0-9]{2}\|0[0-9]{3} \*\*\* ' \
  "SELECT musteri_id, tc_no_maskeli, telefon_maskeli, email_maskeli, ehliyet_no FROM v_musteri_maskeli ORDER BY musteri_id LIMIT 1;"
kontrol personel_ist "v_aktif_kiralamalar: yalnızca İstanbul (şube 1)" IZIN '^subeler=1 kayit=[1-9]' "$(subeler v_aktif_kiralamalar)"
kontrol personel_ist "v_musait_araclar: yalnızca şube 1" IZIN '^subeler=1 kayit=[1-9]' "$(subeler v_musait_araclar)"
kontrol personel_ist "kiralama tablosu (RLS): yalnızca şube 1" IZIN '^subeler=1 kayit=[1-9]' \
  "SELECT 'subeler=' || string_agg(DISTINCT a.sube_id::text, ',') || ' kayit=' || count(*) FROM kiralama k JOIN arac a USING (arac_id);"
kontrol personel_ist "arac tablosu (RLS): yalnızca şube 1" IZIN '^subeler=1 kayit=[1-9]' "$(subeler arac)"
kontrol personel_ist "personel: izinsiz kolon (db_kullanici)" RED "permission denied for table personel" \
  "SELECT db_kullanici FROM personel LIMIT 1;"
kontrol personel_ist "odeme tablosu" RED "permission denied for table odeme" "SELECT count(*) FROM odeme;"
kontrol personel_ist "kiralama'ya doğrudan INSERT" RED "permission denied for table kiralama" \
  "INSERT INTO kiralama (arac_id, musteri_id, personel_id, baslangic, bitis, baslangic_km, gunluk_ucret, toplam_ucret) VALUES ($IST_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, 0, 1, 3);"
kontrol personel_ist "kendi şubesinde kiralama (procedure)" IZIN '^[0-9]+$' \
  "BEGIN; CALL sp_kiralama_olustur($IST_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, NULL); ROLLBACK;"
kontrol personel_ist "Ankara aracını kiralama" RED "kendi şubesindeki araçları" \
  "CALL sp_kiralama_olustur($ANK_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, NULL);"
kontrol personel_ist "başka personel adına kiralama" RED "Başka bir personel adına" \
  "CALL sp_kiralama_olustur($ANK_ARAC, $MUSTERI, $PERSONEL_ANK, current_date, current_date + 3, NULL);"
kontrol personel_ist "Ankara kiralamasını RLS ile görme" IZIN '^0$' \
  "SELECT count(*) FROM kiralama WHERE kiralama_id = $ANK_KIRALAMA;"
kontrol personel_ist "Ankara kiralamasını iade (procedure RLS'i atlar, kendi kontrolü reddeder)" RED "başka bir şubeye ait" \
  "CALL sp_arac_iade($ANK_KIRALAMA, $ANK_KM, 'nakit');"

kontrol personel_ist "musteri'ye doğrudan INSERT" RED "permission denied for table musteri" \
  "INSERT INTO musteri (tc_no, ad, soyad, dogum_tarihi, telefon, ehliyet_no, ehliyet_tarihi) VALUES ('19999999970', 'A', 'B', '1990-01-01', '05320000000', 'TEST-YETKI', '2015-01-01');"
kontrol personel_ist "müşteri ekleme (procedure)" IZIN '^[0-9]+$' \
  "BEGIN; CALL sp_musteri_ekle($YENI_MUSTERI); ROLLBACK;"

# ---------------- personel_ank ----------------
kontrol personel_ank "v_aktif_kiralamalar: yalnızca Ankara (şube 2)" IZIN '^subeler=2 kayit=[1-9]' "$(subeler v_aktif_kiralamalar)"
kontrol personel_ank "kiralama tablosu (RLS): yalnızca şube 2" IZIN '^subeler=2 kayit=[1-9]' \
  "SELECT 'subeler=' || string_agg(DISTINCT a.sube_id::text, ',') || ' kayit=' || count(*) FROM kiralama k JOIN arac a USING (arac_id);"
kontrol personel_ank "musteri tablosu doğrudan" RED "permission denied for table musteri" "SELECT * FROM musteri LIMIT 1;"
kontrol personel_ank "Ankara kiralamasını görme" IZIN '^1$' "SELECT count(*) FROM kiralama WHERE kiralama_id = $ANK_KIRALAMA;"

# ---------------- muhasebe1 ----------------
kontrol muhasebe1 "odeme tablosu" IZIN '^odeme=[1-9][0-9]* toplam=' \
  "SELECT 'odeme=' || count(*) || ' toplam=' || sum(tutar) FROM odeme;"
kontrol muhasebe1 "v_odeme_ozeti" IZIN '\|' \
  "SELECT kiralama_id, sube_adi, beklenen_tutar, odenen_tutar, kalan_bakiye FROM v_odeme_ozeti ORDER BY kiralama_id LIMIT 1;"
kontrol muhasebe1 "mv_sube_aylik_gelir" IZIN '^[1-9][0-9]*$' "SELECT count(*) FROM mv_sube_aylik_gelir;"
kontrol muhasebe1 "musteri tablosu doğrudan" RED "permission denied for table musteri" "SELECT * FROM musteri LIMIT 1;"
kontrol muhasebe1 "v_musteri_maskeli (yetki yok)" RED "permission denied for view v_musteri_maskeli" \
  "SELECT * FROM v_musteri_maskeli LIMIT 1;"
kontrol muhasebe1 "fn_maskele_tc (yetki yok; v_odeme_ozeti'ye gerekmiyor)" RED "permission denied for function fn_maskele_tc" \
  "SELECT fn_maskele_tc('12345678901');"
kontrol muhasebe1 "kiralama: izinli kolonlar, tüm şubeler" IZIN "^kayit=$TOPLAM_KIRALAMA " \
  "SELECT 'kayit=' || count(*) || ' toplam=' || sum(toplam_ucret + ceza_tutari) FROM kiralama;"
kontrol muhasebe1 "kiralama: izinsiz kolon (musteri_id)" RED "permission denied for table kiralama" \
  "SELECT musteri_id FROM kiralama LIMIT 1;"
kontrol muhasebe1 "kiralama: SELECT *" RED "permission denied for table kiralama" "SELECT * FROM kiralama LIMIT 1;"
kontrol muhasebe1 "v_aktif_kiralamalar (yetki yok)" RED "permission denied for view v_aktif_kiralamalar" \
  "SELECT count(*) FROM v_aktif_kiralamalar;"
kontrol muhasebe1 "kiralama procedure'ü (yetki yok)" RED "permission denied for procedure sp_kiralama_olustur" \
  "CALL sp_kiralama_olustur($IST_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, NULL);"

kontrol muhasebe1 "müşteri ekleme procedure'ü (yetki yok)" RED "permission denied for procedure sp_musteri_ekle" \
  "CALL sp_musteri_ekle($YENI_MUSTERI);"

# ---------------- yonetici1 ----------------
kontrol yonetici1 "musteri: ham TC no görünür" IZIN '^[1-9][0-9]{10}\|' \
  "SELECT tc_no, telefon, email FROM musteri ORDER BY musteri_id LIMIT 1;"
kontrol yonetici1 "v_aktif_kiralamalar: tüm şubeler" IZIN '^subeler=1,2,3,4,5,6 ' "$(subeler v_aktif_kiralamalar)"
kontrol yonetici1 "kiralama: tüm kayıtlar" IZIN "^$TOPLAM_KIRALAMA$" "SELECT count(*) FROM kiralama;"
kontrol yonetici1 "REFRESH MATERIALIZED VIEW CONCURRENTLY (PG17 MAINTAIN)" IZIN '^tamam$' \
  "REFRESH MATERIALIZED VIEW CONCURRENTLY mv_sube_aylik_gelir; SELECT 'tamam';"
kontrol yonetici1 "Ankara kiralamasını iade (yönetici tüm şubeler)" IZIN '^iade=tamam$' \
  "BEGIN; CALL sp_arac_iade($ANK_KIRALAMA, $ANK_KM, 'nakit'); SELECT 'iade=tamam'; ROLLBACK;"

# ---------------- app_kullanici ----------------
kontrol app_kullanici "kiralama'ya doğrudan INSERT" RED "permission denied for table kiralama" \
  "INSERT INTO kiralama (arac_id, musteri_id, personel_id, baslangic, bitis, baslangic_km, gunluk_ucret, toplam_ucret) VALUES ($IST_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, 0, 1, 3);"
kontrol app_kullanici "arac'ta doğrudan UPDATE" RED "permission denied for table arac" "UPDATE arac SET km = 0 WHERE arac_id = $IST_ARAC;"
kontrol app_kullanici "odeme'den doğrudan DELETE" RED "permission denied for table odeme" "DELETE FROM odeme WHERE odeme_id = 1;"
kontrol app_kullanici "musteri tablosu doğrudan" RED "permission denied for table musteri" "SELECT * FROM musteri LIMIT 1;"
kontrol app_kullanici "CALL sp_kiralama_olustur" IZIN '^[0-9]+$' \
  "BEGIN; CALL sp_kiralama_olustur($IST_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, NULL); ROLLBACK;"
kontrol app_kullanici "v_musteri_maskeli" IZIN '\*' "SELECT tc_no_maskeli FROM v_musteri_maskeli LIMIT 1;"
kontrol app_kullanici "v_aktif_kiralamalar: tüm şubeler" IZIN '^subeler=1,2,3,4,5,6 ' "$(subeler v_aktif_kiralamalar)"
kontrol app_kullanici "personel_id'yi db_kullanici eşleşmesiyle bulma (ön yüz)" IZIN "^$PERSONEL_IST$" \
  "SELECT personel_id FROM personel WHERE db_kullanici = 'personel_ist';"
kontrol app_kullanici "SET ROLE postgres (izinsiz rol)" RED 'permission denied to set role "postgres"' \
  "SET ROLE postgres;"

# ---------------- Ön yüz yolu: app_kullanici + SET LOCAL ROLE <demo kullanıcı> ----------------
# Ön yüz her işlemde BEGIN; SET LOCAL ROLE <kullanıcı>; ... ; COMMIT yapar.
# session_user app_kullanici kalır; RLS ve procedure'ler kullanıcıyı SET ROLE
# değerinden bulmalıdır (fn_aktif_kullanici_sube_id, fn_oturum_personeli).
rol() { echo "BEGIN; SET LOCAL ROLE $1; $2 ROLLBACK;"; }
kontrol app_kullanici "→personel_ist: v_aktif_kiralamalar yalnızca şube 1" IZIN '^subeler=1 kayit=[1-9]' \
  "$(rol personel_ist "$(subeler v_aktif_kiralamalar)")"
kontrol app_kullanici "→personel_ank: v_aktif_kiralamalar yalnızca şube 2" IZIN '^subeler=2 kayit=[1-9]' \
  "$(rol personel_ank "$(subeler v_aktif_kiralamalar)")"
kontrol app_kullanici "→personel_ist: musteri tablosu" RED "permission denied for table musteri" \
  "$(rol personel_ist "SELECT * FROM musteri LIMIT 1;")"
kontrol app_kullanici "→personel_ist: kendi şubesinde kiralama (procedure)" IZIN '^[0-9]+$' \
  "$(rol personel_ist "CALL sp_kiralama_olustur($IST_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, NULL);")"
kontrol app_kullanici "→personel_ist: Ankara aracını kiralama" RED "kendi şubesindeki araçları" \
  "$(rol personel_ist "CALL sp_kiralama_olustur($ANK_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, NULL);")"
kontrol app_kullanici "→personel_ist: başka personel adına kiralama" RED "Başka bir personel adına" \
  "$(rol personel_ist "CALL sp_kiralama_olustur($ANK_ARAC, $MUSTERI, $PERSONEL_ANK, current_date, current_date + 3, NULL);")"
kontrol app_kullanici "→personel_ist: Ankara kiralamasını iade" RED "başka bir şubeye ait" \
  "$(rol personel_ist "CALL sp_arac_iade($ANK_KIRALAMA, $ANK_KM, 'nakit');")"
kontrol app_kullanici "→muhasebe1: v_aktif_kiralamalar (yetki yok)" RED "permission denied for view v_aktif_kiralamalar" \
  "$(rol muhasebe1 "SELECT count(*) FROM v_aktif_kiralamalar;")"
kontrol app_kullanici "→muhasebe1: kiralama procedure'ü (yetki yok)" RED "permission denied for procedure sp_kiralama_olustur" \
  "$(rol muhasebe1 "CALL sp_kiralama_olustur($IST_ARAC, $MUSTERI, $PERSONEL_IST, current_date, current_date + 3, NULL);")"
kontrol app_kullanici "→personel_ist: müşteri ekleme, eklenen kayıt maskeli" IZIN '^199\*+70$' \
  "$(rol personel_ist "CALL sp_musteri_ekle($YENI_MUSTERI); SELECT tc_no_maskeli FROM v_musteri_maskeli ORDER BY musteri_id DESC LIMIT 1;")"
kontrol app_kullanici "→muhasebe1: müşteri ekleme (yetki yok)" RED "permission denied for procedure sp_musteri_ekle" \
  "$(rol muhasebe1 "CALL sp_musteri_ekle($YENI_MUSTERI);")"
kontrol app_kullanici "→yonetici1: musteri ham TC no" IZIN '^[1-9][0-9]{10}$' \
  "$(rol yonetici1 "SELECT tc_no FROM musteri LIMIT 1;")"
kontrol app_kullanici "→yonetici1: Ankara kiralamasını iade" IZIN '^iade=tamam$' \
  "$(rol yonetici1 "CALL sp_arac_iade($ANK_KIRALAMA, $ANK_KM, 'nakit'); SELECT 'iade=tamam';")"
kontrol personel_ist "SET ROLE personel_ank (başka kullanıcıya geçiş)" RED 'permission denied to set role "personel_ank"' \
  "SET ROLE personel_ank;"

# ---------------- Yapılandırma kontrolleri (kurulum kullanıcısıyla) ----------------
{
  echo "=== Yapılandırma: RLS durumu ve politikalar"
  admin_psql -F ' | ' -c "SELECT relname, 'rls=' || relrowsecurity, 'force=' || relforcerowsecurity
                          FROM pg_class WHERE relname IN ('arac','kiralama') ORDER BY 1;"
  admin_psql -F ' | ' -c "SELECT tablename, policyname, cmd, array_to_string(roles, ','), qual
                          FROM pg_policies WHERE schemaname = 'public' ORDER BY 1, 2;"
  echo
  echo "=== Yapılandırma: view güvenlik seçenekleri"
  admin_psql -F ' | ' -c "SELECT c.relname, coalesce(array_to_string(c.reloptions, ','), '(varsayılan: sahibin yetkisiyle)')
                          FROM pg_class c WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'v' ORDER BY 1;"
  echo
  echo "=== Gösterim: security_invoker kapatılsaydı (BEGIN/ROLLBACK, kurulum kullanıcısıyla SET SESSION AUTHORIZATION)"
  admin_psql -c "BEGIN;
    ALTER VIEW v_aktif_kiralamalar SET (security_invoker = false);
    SET SESSION AUTHORIZATION personel_ist;
    SELECT 'security_invoker=false → personel_ist görür: subeler=' || string_agg(DISTINCT sube_id::text, ',') || ' kayit=' || count(*) FROM v_aktif_kiralamalar;
    ROLLBACK;"
} >> "$DETAY" 2>&1

BYPASS=$(admin_psql -c "BEGIN;
  ALTER VIEW v_aktif_kiralamalar SET (security_invoker = false);
  SET SESSION AUTHORIZATION personel_ist;
  SELECT string_agg(DISTINCT sube_id::text, ',') FROM v_aktif_kiralamalar;
  ROLLBACK;" 2>&1 | grep -E '^[0-9,]+$')

# ---------------- Özet ----------------
{
  echo "# Yetki testleri — özet"
  echo
  echo "Otomatik üretildi: \`tests/yetki_testleri.sh\` · $(date '+%Y-%m-%d %H:%M') · **$BASARILI / $SAYI OK**"
  echo
  echo "Her kullanıcı kendi adı ve şifresiyle bağlandı. Ayrıntılı çıktılar: \`tests/sonuclar/yetki_testleri.txt\`."
  echo
  echo "| Kullanıcı | Test | Beklenen | Gelen (ilk satır / hata) | Sonuç |"
  echo "|---|---|---|---|---|"
  printf '%s' "$OZET_SATIRLARI"
  echo
  echo "**Gösterim:** \`v_aktif_kiralamalar\` için security_invoker kapatıldığında (sahibinin yetkisiyle çalışan view)"
  echo "personel_ist'in gördüğü şubeler: \`$BYPASS\` — view sahibi süper kullanıcı olduğu için RLS atlanır."
} > "$OZET"

echo
echo "security_invoker=false gösterimi: personel_ist'in gördüğü şubeler = $BYPASS"
echo "Sonuç: $BASARILI / $SAYI OK  →  $OZET, $DETAY"
[[ $BASARILI -eq $SAYI ]]
