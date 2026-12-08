-- =============================================================
-- Araç Kiralama Sistemi — Performans ölçümünde kullanılan sorgular
-- İster 5: Sistemin sık çalıştıracağı kritik sorgular. perf/olcum.sh her
-- sorguyu 07'deki index'ler yokken ve varken EXPLAIN (ANALYZE, BUFFERS)
-- ile ölçer.
--
-- Dosya biçimi (olcum.sh buna göre böler):
--   * İlk "-- @@" satırına kadar olan kısım HAZIRLIK bloğudur: sorgu
--     parametreleri psql değişkenlerine (\gset) alınır. Ölçülmez.
--   * Her "-- @@ <id> | <açıklama>" satırı bir sorgu başlatır; sorgu
--     tek bir ifadedir ve ';' ile biter.
--   * Her ölçüm BEGIN ... ROLLBACK içinde çalışır; yazma testleri (w_)
--     veritabanında iz bırakmaz.
--
-- Dosya tek başına da çalıştırılabilir (sonuçları görmek için):
--   docker compose exec -T db psql -X -U postgres -d arac_kiralama < perf/sorgular.sql
--   (yazma testleri bu durumda gerçekten ekleme yapar; ölçüm dışında
--    çalıştırmayın ya da BEGIN/ROLLBACK içine alın)
-- =============================================================

-- ---- Parametreler ----
-- (a) İstanbul şubesi, ekonomi segmenti, bugünden itibaren 3 gün
SELECT 1 AS sube, 'ekonomi' AS segment, current_date AS bas, current_date + 3 AS bit \gset
-- (b) En çok kiralama yapan müşterinin TC no'su
SELECT m.tc_no FROM musteri m JOIN kiralama k ON k.musteri_id = m.musteri_id
GROUP BY m.tc_no ORDER BY count(*) DESC, m.tc_no LIMIT 1 \gset
-- (c) En çok kiralanan aracın plakası
SELECT a.plaka FROM arac a JOIN kiralama k ON k.arac_id = a.arac_id
GROUP BY a.plaka ORDER BY count(*) DESC, a.plaka LIMIT 1 \gset


-- @@ a_musait_arac | (a) Şube + tarih aralığı + segment için müsait araç arama
SELECT a.arac_id, a.plaka, mr.ad AS marka, mo.ad AS model, mo.segment,
       mo.yakit_tipi, mo.vites, a.gunluk_ucret
FROM arac a
JOIN model mo ON mo.model_id = a.model_id
JOIN marka mr ON mr.marka_id = mo.marka_id
WHERE a.sube_id = :sube
  AND a.durum = 'musait'
  AND mo.segment = :'segment'
  AND NOT EXISTS (
      SELECT 1 FROM kiralama k
      WHERE k.arac_id = a.arac_id
        AND k.durum <> 'iptal'
        AND daterange(k.baslangic, k.bitis, '[)') && daterange(:'bas'::date, :'bit'::date, '[)'))
ORDER BY a.gunluk_ucret;

-- @@ b_musteri_gecmisi | (b) TC no ile bulunan müşterinin kiralama geçmişi ve ödemeleri
SELECT k.kiralama_id, k.baslangic, k.bitis, k.iade_tarihi, k.durum,
       a.plaka, mr.ad || ' ' || mo.ad AS marka_model,
       k.toplam_ucret + k.ceza_tutari AS tutar,
       COALESCE(o.odenen, 0)          AS odenen
FROM musteri m
JOIN kiralama k ON k.musteri_id = m.musteri_id
JOIN arac a     ON a.arac_id    = k.arac_id
JOIN model mo   ON mo.model_id  = a.model_id
JOIN marka mr   ON mr.marka_id  = mo.marka_id
LEFT JOIN LATERAL (
    SELECT sum(od.tutar) AS odenen FROM odeme od WHERE od.kiralama_id = k.kiralama_id
) o ON true
WHERE m.tc_no = :'tc_no'
ORDER BY k.baslangic DESC;

-- @@ c_arac_kiralamalari | (c) Plakaya göre aracın tüm kiralamaları, yeniden eskiye
SELECT k.kiralama_id, k.baslangic, k.bitis, k.iade_tarihi, k.durum,
       k.musteri_id, k.baslangic_km, k.iade_km, k.toplam_ucret
FROM arac a
JOIN kiralama k ON k.arac_id = a.arac_id
WHERE a.plaka = :'plaka'
ORDER BY k.baslangic DESC;

-- @@ d_geciken_iadeler | (d) Geciken iadeler (v_geciken_iadeler)
SELECT * FROM v_geciken_iadeler ORDER BY gecikme_gun DESC, kiralama_id;

-- @@ e1_aylik_gelir_view | (e) Şube bazlı aylık gelir raporu — normal view
SELECT * FROM v_sube_aylik_gelir ORDER BY sube_id, ay;

-- @@ e2_aylik_gelir_mv | (e) Şube bazlı aylık gelir raporu — materialized view
SELECT * FROM mv_sube_aylik_gelir ORDER BY sube_id, ay;

-- @@ f_son30_odeme | (f) Son 30 günün ödemeleri, yönteme göre
SELECT yontem, count(*) AS odeme_sayisi, sum(tutar) AS toplam, round(avg(tutar), 2) AS ortalama
FROM odeme
WHERE odeme_zamani >= now() - INTERVAL '30 days'
GROUP BY yontem
ORDER BY toplam DESC;

-- @@ w1_odeme_ekleme | (yazma maliyeti) odeme tablosuna 20.000 satır ekleme
INSERT INTO odeme (kiralama_id, tutar, odeme_zamani, yontem, kart_son4)
SELECT kiralama_id, tutar, odeme_zamani, yontem, kart_son4
FROM odeme ORDER BY odeme_id LIMIT 20000;

-- @@ w2_kiralama_ekleme | (yazma maliyeti) kiralama tablosuna 20.000 satır ekleme (iptal durumunda; EXCLUDE dışı)
INSERT INTO kiralama (arac_id, musteri_id, personel_id, baslangic, bitis,
                      baslangic_km, gunluk_ucret, toplam_ucret, durum)
SELECT arac_id, musteri_id, personel_id, baslangic, bitis,
       baslangic_km, gunluk_ucret, toplam_ucret, 'iptal'
FROM kiralama ORDER BY kiralama_id LIMIT 20000;
