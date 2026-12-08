-- =============================================================
-- Araç Kiralama Sistemi — Test verisi doğrulama sorguları
-- Çalıştırma:
--   Get-Content tests\veri_dogrulama.sql | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
--   (Git Bash: docker compose exec -T db psql -X -q -U postgres -d arac_kiralama < tests/veri_dogrulama.sql)
-- "hata" sütunu olan kontrollerde beklenen değer 0'dır.
-- =============================================================
\pset footer off

\echo '=== 1) Tablo başına satır sayıları ==='
SELECT 'sube' AS tablo, count(*) AS satir FROM sube
UNION ALL SELECT 'personel', count(*) FROM personel
UNION ALL SELECT 'marka',    count(*) FROM marka
UNION ALL SELECT 'model',    count(*) FROM model
UNION ALL SELECT 'arac',     count(*) FROM arac
UNION ALL SELECT 'musteri',  count(*) FROM musteri
UNION ALL SELECT 'kiralama', count(*) FROM kiralama
UNION ALL SELECT 'odeme',    count(*) FROM odeme
UNION ALL SELECT 'bakim',    count(*) FROM bakim;

\echo '=== 2) Çakışma kontrolleri (Kural 1) ==='
SELECT
  -- Planlanan aralıklar (EXCLUDE'un denetlediği)
  (SELECT count(*) FROM kiralama a JOIN kiralama b
     ON a.arac_id = b.arac_id AND a.kiralama_id < b.kiralama_id
    AND a.durum <> 'iptal' AND b.durum <> 'iptal'
    AND daterange(a.baslangic, a.bitis, '[)') && daterange(b.baslangic, b.bitis, '[)'))   AS planlanan_cakisma_hata,
  -- Gerçek kullanım: geç iade dahil, bir sonraki kiralama gerçek iadeden önce başlamamalı
  (SELECT count(*) FROM (
     SELECT baslangic, lag(COALESCE(iade_tarihi, bitis)) OVER (PARTITION BY arac_id ORDER BY baslangic, kiralama_id) AS onceki_bitis
     FROM kiralama WHERE durum <> 'iptal') x
   WHERE baslangic < onceki_bitis)                                                         AS gercek_cakisma_hata,
  -- Araç başına en fazla bir aktif kiralama
  (SELECT count(*) FROM (SELECT arac_id FROM kiralama WHERE durum = 'aktif'
                         GROUP BY arac_id HAVING count(*) > 1) x)                         AS coklu_aktif_hata;

\echo '=== 3) Ödeme tutarlılığı ==='
WITH o AS (SELECT kiralama_id, sum(tutar) AS odenen, count(*) AS adet FROM odeme GROUP BY kiralama_id)
SELECT
  count(*) FILTER (WHERE k.durum = 'tamamlandi')                                                   AS tamamlanan,
  count(*) FILTER (WHERE k.durum = 'tamamlandi' AND o.odenen IS DISTINCT FROM k.toplam_ucret + k.ceza_tutari) AS tutar_uyusmaz_hata,
  count(*) FILTER (WHERE k.durum <> 'tamamlandi' AND o.kiralama_id IS NOT NULL)                    AS tamamlanmamis_odemeli_hata,
  count(*) FILTER (WHERE o.adet = 1)                                                               AS tek_odemeli,
  count(*) FILTER (WHERE o.adet = 2)                                                               AS iki_odemeli,
  (SELECT sum(toplam_ucret + ceza_tutari) FROM kiralama WHERE durum = 'tamamlandi')                AS beklenen_toplam,
  (SELECT sum(tutar) FROM odeme)                                                                   AS odenen_toplam
FROM kiralama k LEFT JOIN o USING (kiralama_id);

SELECT yontem, count(*) AS adet, round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS yuzde,
       count(*) FILTER (WHERE kart_son4 IS NOT NULL) AS kart_son4_dolu
FROM odeme GROUP BY yontem ORDER BY adet DESC;

\echo '=== 4) Durum dağılımları ==='
SELECT durum, count(*) AS adet, round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS yuzde
FROM kiralama GROUP BY durum ORDER BY adet DESC;

SELECT
  count(*) FILTER (WHERE durum = 'tamamlandi' AND iade_tarihi > bitis)                        AS gec_iade,
  round(100.0 * count(*) FILTER (WHERE durum = 'tamamlandi' AND iade_tarihi > bitis)
              / count(*) FILTER (WHERE durum = 'tamamlandi'), 1)                              AS gec_iade_yuzde,
  count(*) FILTER (WHERE durum = 'tamamlandi' AND iade_tarihi > bitis AND ceza_tutari = 0)   AS cezasiz_gec_hata,
  count(*) FILTER (WHERE ceza_tutari <> 0 AND (durum <> 'tamamlandi' OR
                   ceza_tutari <> (iade_tarihi - bitis) * gunluk_ucret * 1.5))               AS ceza_hesap_hata,
  count(*) FILTER (WHERE durum = 'aktif')                                                     AS aktif,
  count(*) FILTER (WHERE durum = 'aktif' AND bitis < current_date)                            AS aktif_geciken
FROM kiralama;

SELECT a.durum, count(*) AS arac,
       count(*) FILTER (WHERE EXISTS (SELECT 1 FROM kiralama k WHERE k.arac_id = a.arac_id AND k.durum = 'aktif')) AS aktif_kiralamali
FROM arac a GROUP BY a.durum ORDER BY arac DESC;

\echo '=== 5) İş kuralı kontrolleri ==='
SELECT
  -- Kural 2: kiralama başlangıcında 21 yaş ve 2 yıllık ehliyet
  (SELECT count(*) FROM kiralama k JOIN musteri m USING (musteri_id)
    WHERE m.dogum_tarihi + INTERVAL '21 years' > k.baslangic
       OR m.ehliyet_tarihi + INTERVAL '2 years' > k.baslangic)                    AS kural2_hata,
  (SELECT count(*) FROM kiralama k JOIN musteri m USING (musteri_id)
    WHERE m.kayit_tarihi > k.baslangic)                                            AS kayitsiz_kiralama_hata,
  -- Kural 5: indirimli toplam
  (SELECT count(*) FROM kiralama
    WHERE toplam_ucret <> round((bitis - baslangic) * gunluk_ucret *
          (1 - CASE WHEN bitis - baslangic >= 30 THEN 0.20
                    WHEN bitis - baslangic >= 7  THEN 0.10 ELSE 0 END), 2))        AS kural5_hata,
  -- Kural 7: personel aracın şubesinden
  (SELECT count(*) FROM kiralama k JOIN arac a USING (arac_id)
    JOIN personel p USING (personel_id) WHERE p.sube_id <> a.sube_id)              AS kural7_hata,
  -- Kural 8: km zinciri (her kiralamanın başlangıç km'si bir öncekinin iade km'sine eşit)
  (SELECT count(*) FROM (
     SELECT baslangic_km, lag(iade_km) OVER (PARTITION BY arac_id ORDER BY baslangic, kiralama_id) AS onceki
     FROM kiralama WHERE durum <> 'iptal') x
   WHERE onceki IS NOT NULL AND baslangic_km <> onceki)                            AS km_zinciri_hata,
  -- Araç km'si = son iade km'si
  (SELECT count(*) FROM arac a
    WHERE a.km <> COALESCE((SELECT k.iade_km FROM kiralama k
                             WHERE k.arac_id = a.arac_id AND k.durum = 'tamamlandi'
                             ORDER BY k.baslangic DESC LIMIT 1), a.km))           AS arac_km_hata,
  -- Kural 10: bu yıl başlayan kiralamaların ücreti aracın güncel ücretine eşit
  (SELECT count(*) FROM kiralama k JOIN arac a USING (arac_id)
    WHERE date_trunc('year', k.baslangic) = date_trunc('year', current_date)
      AND k.gunluk_ucret <> a.gunluk_ucret)                                        AS kural10_hata;

\echo '=== 6) Bakım (Kural 9): km − son bakım km ==='
SELECT a.durum,
       count(*) AS arac,
       count(*) FILTER (WHERE a.km - COALESCE(b.son_km, 0) >= 10000) AS bakim_gereken,
       round(avg(b.adet), 1) AS ort_bakim_sayisi
FROM arac a
LEFT JOIN (SELECT arac_id, max(bakim_km) AS son_km, count(*) AS adet FROM bakim GROUP BY arac_id) b USING (arac_id)
GROUP BY a.durum ORDER BY arac DESC;

\echo '=== 7) Genel görünüm ==='
SELECT min(baslangic) AS ilk_kiralama, max(baslangic) AS son_kiralama,
       round(avg(bitis - baslangic), 2) AS ort_sure_gun,
       count(*) FILTER (WHERE bitis - baslangic >= 30) AS indirim20,
       count(*) FILTER (WHERE bitis - baslangic BETWEEN 7 AND 29) AS indirim10
FROM kiralama;

SELECT min(adet) AS arac_basi_min, round(avg(adet)) AS arac_basi_ort, max(adet) AS arac_basi_max
FROM (SELECT arac_id, count(*) AS adet FROM kiralama GROUP BY arac_id) x;

SELECT extract(year FROM baslangic)::int AS yil, count(*) AS kiralama,
       round(avg(gunluk_ucret)) AS ort_gunluk_ucret, sum(toplam_ucret + ceza_tutari) AS ciro
FROM kiralama WHERE durum <> 'iptal' GROUP BY 1 ORDER BY 1;

SELECT m.segment, count(*) AS arac, min(a.gunluk_ucret) AS min_ucret, max(a.gunluk_ucret) AS max_ucret
FROM arac a JOIN model m USING (model_id) GROUP BY m.segment ORDER BY min_ucret;

SELECT s.ad AS sube, count(DISTINCT a.arac_id) AS arac, count(DISTINCT p.personel_id) AS personel,
       string_agg(DISTINCT p.db_kullanici, ', ') AS db_kullanicilar
FROM sube s
LEFT JOIN arac a USING (sube_id)
LEFT JOIN personel p ON p.sube_id = s.sube_id
GROUP BY s.sube_id, s.ad ORDER BY s.sube_id;

SELECT plaka, model_yili, km, gunluk_ucret, durum FROM arac ORDER BY arac_id LIMIT 5;
SELECT tc_no, ad, soyad, dogum_tarihi, telefon, email, ehliyet_no, ehliyet_tarihi, kayit_tarihi
FROM musteri ORDER BY musteri_id LIMIT 5;
