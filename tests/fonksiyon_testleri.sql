-- =============================================================
-- Araç Kiralama Sistemi — Fonksiyon testleri (sql/04_fonksiyonlar.sql)
-- Çalıştırma:
--   Get-Content tests\fonksiyon_testleri.sql | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
--   (Git Bash: docker compose exec -T db psql -X -q -U postgres -d arac_kiralama < tests/fonksiyon_testleri.sql)
-- Gerçek (03) test verisiyle çalışır. "sonuc" sütunu OK olmalı;
-- "..._hata" sütunları 0 olmalı.
-- =============================================================
\pset footer off
\pset null '(NULL)'

-- Hata beklenen çağrılar için yardımcı: sorguyu çalıştırır, hatayı
-- yakalayıp "SQLSTATE: mesaj" olarak döndürür (oturum bitince silinir).
CREATE FUNCTION pg_temp.hata(p_sql TEXT) RETURNS TEXT
LANGUAGE plpgsql AS $$
BEGIN
    EXECUTE p_sql;
    RETURN '(hata yok)';
EXCEPTION WHEN OTHERS THEN
    RETURN SQLSTATE || ': ' || SQLERRM;
END $$;


\echo ''
\echo '=== 1) fn_kiralama_ucreti — indirim sınırları (arac_id = 1, 30 gün sonrası) ==='
WITH a AS (SELECT arac_id, plaka, gunluk_ucret FROM arac WHERE arac_id = 1),
     g(gun, oran) AS (VALUES (1, 0.00), (6, 0.00), (7, 0.10), (29, 0.10), (30, 0.20), (90, 0.20))
SELECT a.plaka, a.gunluk_ucret, g.gun,
       fn_indirim_orani(g.gun)                                             AS indirim,
       round(g.gun * a.gunluk_ucret * (1 - g.oran), 2)                     AS beklenen,
       fn_kiralama_ucreti(a.arac_id, current_date + 30, current_date + 30 + g.gun) AS hesaplanan,
       CASE WHEN fn_kiralama_ucreti(a.arac_id, current_date + 30, current_date + 30 + g.gun)
                 = round(g.gun * a.gunluk_ucret * (1 - g.oran), 2)
            THEN 'OK' ELSE 'HATA' END                                      AS sonuc
FROM a CROSS JOIN g ORDER BY g.gun;

\echo ''
\echo '=== 1b) fn_kiralama_ucreti — kayıtlı tutarlarla karşılaştırma ==='
\echo '    Bu yıl başlayan kiralamalar güncel fiyatla yapıldığı için birebir tutmalı.'
\echo '    Önceki yıllar tarihsel fiyatla yapıldığından (Kural 10) farklı çıkması beklenir.'
SELECT CASE WHEN baslangic >= date_trunc('year', current_date) THEN 'bu yıl' ELSE 'önceki yıllar' END AS donem,
       count(*) AS kiralama,
       count(*) FILTER (WHERE fn_kiralama_ucreti(arac_id, baslangic, bitis) <> toplam_ucret) AS farkli,
       round(avg(fn_kiralama_ucreti(arac_id, baslangic, bitis) / toplam_ucret), 2)        AS bugunku_fiyat_orani
FROM kiralama
WHERE durum <> 'iptal'
GROUP BY 1 ORDER BY 1 DESC;

\echo ''
\echo '=== 1c) fn_kiralama_ucreti — hata durumları ==='
SELECT aciklama, pg_temp.hata(sorgu) AS sonuc
FROM (VALUES
    ('Olmayan araç',          'SELECT fn_kiralama_ucreti(999999, current_date, current_date + 3)'),
    ('Bitiş = başlangıç',     'SELECT fn_kiralama_ucreti(1, current_date, current_date)'),
    ('Bitiş < başlangıç',     'SELECT fn_kiralama_ucreti(1, current_date, current_date - 2)'),
    ('91 gün',                'SELECT fn_kiralama_ucreti(1, current_date, current_date + 91)'),
    ('NULL başlangıç',        'SELECT fn_kiralama_ucreti(1, NULL, current_date)')
) AS v(aciklama, sorgu);


\echo ''
\echo '=== 2) fn_arac_musait_mi — senaryolar ==='
WITH
aktif AS (   -- gecikmemiş bir aktif kiralama
    SELECT arac_id, baslangic, bitis FROM kiralama
    WHERE durum = 'aktif' AND bitis > current_date + 1 ORDER BY kiralama_id LIMIT 1),
geciken AS ( -- planlanan bitişi geçmiş, iade edilmemiş aktif kiralama
    SELECT arac_id, baslangic, bitis FROM kiralama
    WHERE durum = 'aktif' AND bitis < current_date ORDER BY kiralama_id LIMIT 1),
musait AS (SELECT arac_id FROM arac WHERE durum = 'musait'  ORDER BY arac_id LIMIT 1),
bakimda AS (SELECT arac_id FROM arac WHERE durum = 'bakimda' ORDER BY arac_id LIMIT 1),
pasif   AS (SELECT arac_id FROM arac WHERE durum = 'pasif'   ORDER BY arac_id LIMIT 1),
gecmis AS (  -- müsait bir aracın geçmişteki tamamlanmış kiralaması
    SELECT k.arac_id, k.baslangic, k.bitis FROM kiralama k JOIN musait USING (arac_id)
    WHERE k.durum = 'tamamlandi' ORDER BY k.baslangic DESC LIMIT 1),
iptal AS (   -- başka hiçbir kiralamayla çakışmayan iptal edilmiş kiralama aralığı
    SELECT k.arac_id, k.baslangic, k.bitis FROM kiralama k JOIN arac a USING (arac_id)
    WHERE k.durum = 'iptal' AND a.durum = 'musait'
      AND NOT EXISTS (SELECT 1 FROM kiralama x
                      WHERE x.arac_id = k.arac_id AND x.durum <> 'iptal'
                        AND daterange(x.baslangic, x.bitis, '[)') && daterange(k.baslangic, k.bitis, '[)'))
    ORDER BY k.kiralama_id LIMIT 1),
senaryo(no, aciklama, arac_id, bas, bit, beklenen) AS (
    SELECT 1, 'Kirada araç, aktif kiralamayla çakışan aralık',      arac_id, current_date, current_date + 1, false FROM aktif
    UNION ALL
    SELECT 2, 'Kirada araç, aktif kiralamanın son gününü kapsıyor', arac_id, bitis - 1, bitis + 2, false FROM aktif
    UNION ALL
    SELECT 3, 'Kirada araç, iade gününden itibaren ([) sınırı)',    arac_id, bitis, bitis + 3, true FROM aktif
    UNION ALL
    SELECT 4, 'Gecikmiş iade: plan bitti ama araç gelmedi',        arac_id, current_date + 1, current_date + 4, false FROM geciken
    UNION ALL
    SELECT 5, 'Müsait araç, gelecek tarih',                         arac_id, current_date + 1, current_date + 4, true FROM musait
    UNION ALL
    SELECT 6, 'Müsait araç, geçmişteki tamamlanmış kiralamayla çakışma', arac_id, baslangic, bitis, false FROM gecmis
    UNION ALL
    SELECT 7, 'İptal edilmiş kiralamanın aralığı (iptal sayılmaz)', arac_id, baslangic, bitis, true FROM iptal
    UNION ALL
    SELECT 8, 'Bakımdaki araç, gelecek tarih',                      arac_id, current_date + 10, current_date + 13, false FROM bakimda
    UNION ALL
    SELECT 9, 'Pasif araç, gelecek tarih',                          arac_id, current_date + 10, current_date + 13, false FROM pasif
)
SELECT s.no, s.aciklama, s.arac_id, a.durum AS arac_durum, s.bas, s.bit,
       s.beklenen, fn_arac_musait_mi(s.arac_id, s.bas, s.bit) AS hesaplanan,
       CASE WHEN fn_arac_musait_mi(s.arac_id, s.bas, s.bit) = s.beklenen THEN 'OK' ELSE 'HATA' END AS sonuc
FROM senaryo s JOIN arac a USING (arac_id)
ORDER BY s.no;

\echo ''
\echo '=== 2b) fn_arac_musait_mi — hata durumları ==='
SELECT aciklama, pg_temp.hata(sorgu) AS sonuc
FROM (VALUES
    ('Olmayan araç',      'SELECT fn_arac_musait_mi(999999, current_date, current_date + 3)'),
    ('Bitiş < başlangıç', 'SELECT fn_arac_musait_mi(1, current_date, current_date - 1)'),
    ('NULL bitiş',        'SELECT fn_arac_musait_mi(1, current_date, NULL)')
) AS v(aciklama, sorgu);


\echo ''
\echo '=== 3) fn_gecikme_cezasi — tüm tamamlanmış kiralamalarda kayıtlı cezayla karşılaştırma ==='
SELECT count(*)                                                                    AS tamamlanan,
       count(*) FILTER (WHERE iade_tarihi > bitis)                                 AS gec_iade,
       count(*) FILTER (WHERE fn_gecikme_cezasi(kiralama_id, iade_tarihi) <> ceza_tutari) AS uyusmaz_hata
FROM kiralama WHERE durum = 'tamamlandi';

\echo ''
\echo '=== 3b) fn_gecikme_cezasi — örnekler ==='
WITH
gec AS (SELECT * FROM kiralama WHERE durum = 'tamamlandi' AND iade_tarihi > bitis ORDER BY kiralama_id LIMIT 1),
zamaninda AS (SELECT * FROM kiralama WHERE durum = 'tamamlandi' AND iade_tarihi = bitis ORDER BY kiralama_id LIMIT 1),
geciken AS (SELECT * FROM kiralama WHERE durum = 'aktif' AND bitis < current_date ORDER BY kiralama_id LIMIT 1),
ornek(no, aciklama, kiralama_id, bitis, gunluk_ucret, iade) AS (
    SELECT 1, 'Tamamlanmış, geç iade',           kiralama_id, bitis, gunluk_ucret, iade_tarihi FROM gec
    UNION ALL
    SELECT 2, 'Tamamlanmış, zamanında iade',     kiralama_id, bitis, gunluk_ucret, iade_tarihi FROM zamaninda
    UNION ALL
    SELECT 3, 'Erken iade (varsayımsal)',        kiralama_id, bitis, gunluk_ucret, bitis - 1   FROM zamaninda
    UNION ALL
    SELECT 4, 'Aktif, gecikmiş; bugün iade edilse', kiralama_id, bitis, gunluk_ucret, current_date FROM geciken
    UNION ALL
    SELECT 5, 'Aktif, gecikmiş; 3 gün sonra iade edilse', kiralama_id, bitis, gunluk_ucret, current_date + 3 FROM geciken
)
SELECT o.no, o.aciklama, o.kiralama_id, o.bitis, o.iade, GREATEST(o.iade - o.bitis, 0) AS gecikme_gun,
       o.gunluk_ucret,
       round(GREATEST(o.iade - o.bitis, 0) * o.gunluk_ucret * 1.5, 2) AS beklenen,
       fn_gecikme_cezasi(o.kiralama_id, o.iade) AS hesaplanan,
       CASE WHEN fn_gecikme_cezasi(o.kiralama_id, o.iade)
                 = round(GREATEST(o.iade - o.bitis, 0) * o.gunluk_ucret * 1.5, 2)
            THEN 'OK' ELSE 'HATA' END AS sonuc
FROM ornek o ORDER BY o.no;

\echo ''
\echo '=== 3c) fn_gecikme_cezasi — hata durumları ==='
SELECT aciklama, pg_temp.hata(sorgu) AS sonuc
FROM (VALUES
    ('Olmayan kiralama',          'SELECT fn_gecikme_cezasi(999999, current_date)'),
    ('İptal edilmiş kiralama',    format('SELECT fn_gecikme_cezasi(%s, current_date)',
                                         (SELECT min(kiralama_id) FROM kiralama WHERE durum = 'iptal'))),
    ('İade başlangıçtan önce',    format('SELECT fn_gecikme_cezasi(%s, DATE %L)',
                                         (SELECT min(kiralama_id) FROM kiralama WHERE durum = 'tamamlandi'),
                                         (SELECT baslangic - 1 FROM kiralama
                                           WHERE kiralama_id = (SELECT min(kiralama_id) FROM kiralama WHERE durum = 'tamamlandi')))),
    ('NULL iade tarihi',          'SELECT fn_gecikme_cezasi(1, NULL)')
) AS v(aciklama, sorgu);


\echo ''
\echo '=== 4) Maskeleme — sabit örnekler ==='
SELECT fonksiyon, girdi, beklenen, cikti,
       CASE WHEN cikti IS NOT DISTINCT FROM beklenen THEN 'OK' ELSE 'HATA' END AS sonuc
FROM (
    SELECT 'fn_maskele_tc' AS fonksiyon, g AS girdi, b AS beklenen, fn_maskele_tc(g) AS cikti
    FROM (VALUES ('12345678901', '123******01'), ('12345', '*****'), (NULL, NULL)) v(g, b)
    UNION ALL
    SELECT 'fn_maskele_telefon', g, b, fn_maskele_telefon(g)
    FROM (VALUES ('05321234567',       '0532 *** 45 67'),
                 ('0532 123 45 67',    '0532 *** 45 67'),
                 ('5321234567',        '0532 *** 45 67'),
                 ('+90 532 123 45 67', '0532 *** 45 67'),
                 ('0212 345 67 80',    '0212 *** 67 80'),
                 ('12345',             '*****'),
                 (NULL,                NULL)) v(g, b)
    UNION ALL
    SELECT 'fn_maskele_email', g, b, fn_maskele_email(g)
    FROM (VALUES ('ahmet.yilmaz@mail.com', 'a***z@mail.com'),
                 ('a@mail.com',            'a***@mail.com'),
                 ('gecersiz',              'g***'),
                 (NULL,                    NULL)) v(g, b)
) t;

\echo ''
\echo '=== 4b) Maskeleme — gerçek müşteri verisi ==='
SELECT musteri_id, tc_no, fn_maskele_tc(tc_no) AS tc_maskeli,
       telefon, fn_maskele_telefon(telefon) AS telefon_maskeli,
       email, fn_maskele_email(email) AS email_maskeli
FROM musteri WHERE musteri_id IN (1, 2, 3, 4, 5) ORDER BY musteri_id;

\echo ''
\echo '=== 4c) Maskeleme — tüm müşterilerde biçim kontrolü ==='
SELECT count(*) AS musteri,
       count(*) FILTER (WHERE fn_maskele_tc(tc_no) !~ '^[1-9][0-9]{2}\*{6}[0-9]{2}$')               AS tc_bicim_hata,
       count(*) FILTER (WHERE fn_maskele_telefon(telefon) !~ '^05[0-9]{2} \*\*\* [0-9]{2} [0-9]{2}$') AS telefon_bicim_hata,
       count(*) FILTER (WHERE email IS NOT NULL AND fn_maskele_email(email) !~ '^.\*\*\*.@example\.(com|net|org)$') AS email_bicim_hata,
       count(*) FILTER (WHERE email IS NULL AND fn_maskele_email(email) IS NOT NULL)                AS email_null_hata
FROM musteri;


\echo ''
\echo '=== 5) Fonksiyon özellikleri (pg_proc) ==='
SELECT p.proname AS fonksiyon,
       pg_get_function_identity_arguments(p.oid) AS parametreler,
       pg_get_function_result(p.oid)            AS donus,
       l.lanname AS dil,
       CASE p.provolatile WHEN 'i' THEN 'IMMUTABLE' WHEN 's' THEN 'STABLE' ELSE 'VOLATILE' END AS volatility,
       p.proisstrict AS strict,
       obj_description(p.oid, 'pg_proc') IS NOT NULL AS yorum_var
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
JOIN pg_language  l ON l.oid = p.prolang
WHERE n.nspname = 'public' AND p.proname LIKE 'fn\_%'
ORDER BY p.proname;
