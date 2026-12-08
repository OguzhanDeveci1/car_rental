-- =============================================================
-- Araç Kiralama Sistemi — View testleri (sql/05_viewlar.sql)
-- Çalıştırma:
--   Get-Content tests\view_testleri.sql | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
--   (Git Bash: docker compose exec -T db psql -X -q -U postgres -d arac_kiralama < tests/view_testleri.sql)
-- "..._hata" sütunları 0 olmalı.
-- =============================================================
\pset footer off
\pset null '(NULL)'

\echo ''
\echo '=== 0) Satır sayıları ==='
SELECT 'v_musait_araclar' AS view, count(*) AS satir FROM v_musait_araclar
UNION ALL SELECT 'v_aktif_kiralamalar',        count(*) FROM v_aktif_kiralamalar
UNION ALL SELECT 'v_geciken_iadeler',          count(*) FROM v_geciken_iadeler
UNION ALL SELECT 'v_bakimi_yaklasan_araclar',  count(*) FROM v_bakimi_yaklasan_araclar
UNION ALL SELECT 'v_musteri_maskeli',          count(*) FROM v_musteri_maskeli
UNION ALL SELECT 'v_musteri_kiralama_gecmisi', count(*) FROM v_musteri_kiralama_gecmisi
UNION ALL SELECT 'v_odeme_ozeti',              count(*) FROM v_odeme_ozeti
UNION ALL SELECT 'v_sube_aylik_gelir',         count(*) FROM v_sube_aylik_gelir
UNION ALL SELECT 'mv_sube_aylik_gelir',        count(*) FROM mv_sube_aylik_gelir;


\echo ''
\echo '=== 1) v_musait_araclar ==='
SELECT * FROM v_musait_araclar ORDER BY arac_id LIMIT 5;
SELECT (SELECT count(*) FROM arac WHERE durum = 'musait')                       AS durumu_musait_arac,
       (SELECT count(*) FROM v_musait_araclar)                                  AS viewdaki,
       (SELECT count(*) FROM v_musait_araclar v JOIN arac a USING (arac_id)
         WHERE a.durum <> 'musait'
            OR EXISTS (SELECT 1 FROM kiralama k WHERE k.arac_id = v.arac_id AND k.durum = 'aktif')) AS kirada_veya_bakimda_hata;


\echo ''
\echo '=== 2) v_aktif_kiralamalar ==='
SELECT * FROM v_aktif_kiralamalar ORDER BY kalan_gun, kiralama_id LIMIT 5;
SELECT count(*)                                         AS aktif,
       count(*) FILTER (WHERE gecikmis)                 AS gecikmis,
       count(*) FILTER (WHERE gecikmis <> (kalan_gun < 0)) AS kalan_gun_hata,
       (SELECT count(*) FROM kiralama WHERE durum = 'aktif') - count(*) AS eksik_satir_hata
FROM v_aktif_kiralamalar;


\echo ''
\echo '=== 3) v_geciken_iadeler ==='
SELECT * FROM v_geciken_iadeler ORDER BY gecikme_gun DESC, kiralama_id LIMIT 5;
SELECT count(*)                                                              AS geciken,
       count(*) FILTER (WHERE gecikme_gun <= 0 OR bitis >= current_date)     AS gecikmemis_hata,
       count(*) FILTER (WHERE tahmini_ceza <> round(gecikme_gun * gunluk_ucret * 1.5, 2)) AS ceza_hata,
       (SELECT count(*) FROM v_aktif_kiralamalar WHERE gecikmis) - count(*)  AS aktif_view_uyumsuz_hata,
       min(gecikme_gun) AS min_gecikme, max(gecikme_gun) AS max_gecikme, sum(tahmini_ceza) AS toplam_tahmini_ceza
FROM v_geciken_iadeler;


\echo ''
\echo '=== 4) v_bakimi_yaklasan_araclar ==='
SELECT * FROM v_bakimi_yaklasan_araclar ORDER BY bakima_kalan_km, arac_id LIMIT 5;
SELECT bakim_durumu, durum, count(*) AS arac
FROM v_bakimi_yaklasan_araclar GROUP BY 1, 2 ORDER BY 1, 2;
SELECT count(*) FILTER (WHERE son_bakimdan_beri_km < 9000)                         AS esik_alti_hata,
       count(*) FILTER (WHERE bakima_kalan_km <> 10000 - son_bakimdan_beri_km)     AS kalan_km_hata,
       (SELECT count(*) FROM arac WHERE durum = 'bakimda')
         - count(*) FILTER (WHERE durum = 'bakimda')                               AS bakimdaki_eksik_hata
FROM v_bakimi_yaklasan_araclar;


\echo ''
\echo '=== 5) v_musteri_maskeli ==='
SELECT * FROM v_musteri_maskeli ORDER BY musteri_id LIMIT 5;
\echo '--- Kolonlar (ham tc_no/telefon/email/ehliyet_tarihi/dogum_tarihi bulunmamalı):'
SELECT string_agg(column_name, ', ' ORDER BY ordinal_position) AS kolonlar,
       count(*) FILTER (WHERE column_name IN ('tc_no', 'telefon', 'email', 'dogum_tarihi', 'ehliyet_tarihi')) AS ham_kolon_hata
FROM information_schema.columns WHERE table_name = 'v_musteri_maskeli';
SELECT count(*)                                              AS musteri,
       count(*) FILTER (WHERE kiralayabilir)                 AS kiralayabilir,
       count(*) FILTER (WHERE ehliyet_no <> '***')           AS ehliyet_gorunur_hata,
       count(*) FILTER (WHERE tc_no_maskeli !~ '\*')         AS tc_maskesiz_hata,
       count(*) FILTER (WHERE telefon_maskeli !~ '\*')       AS telefon_maskesiz_hata,
       count(*) FILTER (WHERE email_maskeli IS NULL)         AS email_yok
FROM v_musteri_maskeli;


\echo ''
\echo '=== 6) v_musteri_kiralama_gecmisi ==='
SELECT * FROM v_musteri_kiralama_gecmisi ORDER BY toplam_harcama DESC, musteri_id LIMIT 5;
SELECT count(*)                                                             AS musteri,
       count(*) FILTER (WHERE kiralama_sayisi = 0)                          AS hic_kiralamayan,
       sum(kiralama_sayisi) - (SELECT count(*) FROM kiralama WHERE durum <> 'iptal') AS sayi_toplam_hata,
       sum(iptal_sayisi)    - (SELECT count(*) FROM kiralama WHERE durum =  'iptal') AS iptal_toplam_hata,
       sum(toplam_harcama)  - (SELECT sum(toplam_ucret + ceza_tutari) FROM kiralama WHERE durum <> 'iptal') AS harcama_toplam_hata
FROM v_musteri_kiralama_gecmisi;
SELECT en_cok_segment, count(*) AS musteri FROM v_musteri_kiralama_gecmisi GROUP BY 1 ORDER BY 2 DESC;


\echo ''
\echo '=== 7) v_odeme_ozeti ==='
SELECT * FROM v_odeme_ozeti ORDER BY kiralama_id LIMIT 5;
SELECT kiralama_durumu, odeme_durumu, count(*) AS kiralama,
       sum(beklenen_tutar) AS beklenen, sum(odenen_tutar) AS odenen, sum(kalan_bakiye) AS kalan
FROM v_odeme_ozeti GROUP BY 1, 2 ORDER BY 1, 2;
SELECT count(*) FILTER (WHERE kiralama_durumu = 'tamamlandi' AND kalan_bakiye <> 0) AS tamamlanan_bakiye_hata,
       count(*) FILTER (WHERE kiralama_durumu = 'iptal')                             AS iptal_listelenmis_hata
FROM v_odeme_ozeti;


\echo ''
\echo '=== 8) v_sube_aylik_gelir / mv_sube_aylik_gelir ==='
SELECT * FROM mv_sube_aylik_gelir ORDER BY ay DESC, sube_id LIMIT 6;
SELECT (SELECT count(*) FROM (SELECT * FROM v_sube_aylik_gelir EXCEPT SELECT * FROM mv_sube_aylik_gelir) x) AS viewde_olup_mvde_olmayan_hata,
       (SELECT count(*) FROM (SELECT * FROM mv_sube_aylik_gelir EXCEPT SELECT * FROM v_sube_aylik_gelir) x) AS mvde_olup_viewde_olmayan_hata,
       (SELECT sum(toplam_gelir) FROM mv_sube_aylik_gelir)
         - (SELECT sum(toplam_ucret + ceza_tutari) FROM kiralama WHERE durum <> 'iptal')                     AS gelir_toplam_hata;
\echo '--- REFRESH MATERIALIZED VIEW CONCURRENTLY (UNIQUE index gerektirir):'
REFRESH MATERIALIZED VIEW CONCURRENTLY mv_sube_aylik_gelir;
SELECT 'CONCURRENTLY yenileme başarılı' AS sonuc, count(*) AS satir FROM mv_sube_aylik_gelir;


\echo ''
\echo '=== 9) View seçenekleri ve açıklamaları ==='
SELECT c.relname AS view,
       CASE c.relkind WHEN 'v' THEN 'view' WHEN 'm' THEN 'materialized' END AS tur,
       COALESCE(array_to_string(c.reloptions, ', '), '-') AS secenekler,
       obj_description(c.oid, 'pg_class') IS NOT NULL      AS yorum_var
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('v', 'm')
ORDER BY c.relkind DESC, c.relname;
