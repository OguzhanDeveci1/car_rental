-- =============================================================
-- Araç Kiralama Sistemi — Procedure testleri (sql/06_procedurelar.sql)
-- Çalıştırma:
--   Get-Content tests\procedure_testleri.sql | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
--   (Git Bash: docker compose exec -T db psql -X -q -U postgres -d arac_kiralama < tests/procedure_testleri.sql)
-- Gerçek (03) test verisiyle çalışır. Her senaryo BEGIN ... ROLLBACK
-- içindedir; veritabanında kalıcı değişiklik olmaz.
-- "sonuc" sütunları OK olmalı. Procedure'lerin NOTICE mesajları
-- senaryoların arasında görünür.
--
-- Not: Oturum kimliğine dayalı kontroller (personel_ist'in başka şubede
-- işlem yapamaması, muhasebe1'in kiralama yapamaması) demo kullanıcılar
-- 08'de oluşturulduktan sonra SET SESSION AUTHORIZATION ile test edilecek.
-- Burada bağlanan kullanıcı postgres'tir (personel değil); şube kontrolü
-- p_personel_id parametresi üzerinden test edilir.
-- =============================================================
\pset footer off
\pset null '(NULL)'
\set ON_ERROR_STOP 1

-- Hata beklenen çağrılar için yardımcı: komutu çalıştırır, hatayı yakalar.
-- Hata kodu beklenen kodla aynıysa sonuc = OK. EXCEPTION bloğu bir alt
-- işlem (savepoint) açtığı için başarısız çağrının etkisi geri alınır.
CREATE FUNCTION pg_temp.hata_testi(p_test TEXT, p_beklenen TEXT, p_sql TEXT)
RETURNS TABLE (test TEXT, beklenen TEXT, gelen TEXT, mesaj TEXT, ipucu TEXT, sonuc TEXT)
LANGUAGE plpgsql AS $$
DECLARE
    v_kod TEXT; v_mesaj TEXT; v_ipucu TEXT;
BEGIN
    BEGIN
        EXECUTE p_sql;
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_kod = RETURNED_SQLSTATE, v_mesaj = MESSAGE_TEXT, v_ipucu = PG_EXCEPTION_HINT;
        RETURN QUERY SELECT p_test, p_beklenen, v_kod, v_mesaj, nullif(v_ipucu, ''),
                            CASE WHEN v_kod = p_beklenen THEN 'OK' ELSE 'HATA' END;
        RETURN;
    END;
    RETURN QUERY SELECT p_test, p_beklenen, '(hata yok)', NULL::text, NULL::text, 'HATA';
END $$;


-- -------------------------------------------------------------
-- Test nesnelerini seç (\gset ile psql değişkenlerine)
-- -------------------------------------------------------------
-- İstanbul şubesinde, önümüzdeki 30 gün müsait, bakıma uzak bir araç
SELECT a.arac_id AS arac, a.plaka AS arac_plaka, a.km AS arac_km
FROM arac a
WHERE a.sube_id = 1 AND a.durum = 'musait'
  AND fn_arac_musait_mi(a.arac_id, current_date, current_date + 30)
  AND a.km - COALESCE((SELECT max(b.bakim_km) FROM bakim b WHERE b.arac_id = a.arac_id), 0) < 9000
ORDER BY a.arac_id LIMIT 1 \gset

SELECT personel_id AS personel     FROM personel WHERE db_kullanici = 'personel_ist' \gset
SELECT personel_id AS personel_ank FROM personel WHERE db_kullanici = 'personel_ank' \gset
SELECT personel_id AS muhasebe     FROM personel WHERE db_kullanici = 'muhasebe1' \gset

-- Kural 2'yi rahatça sağlayan müşteri (30+ yaş, 5+ yıllık ehliyet)
SELECT musteri_id AS musteri FROM musteri
WHERE dogum_tarihi <= current_date - INTERVAL '30 years'
  AND ehliyet_tarihi <= current_date - INTERVAL '5 years'
ORDER BY musteri_id LIMIT 1 \gset

-- Bakımdaki araç ve o şubenin bir personeli
SELECT a.arac_id AS bakim_arac, p.personel_id AS bakim_personel
FROM arac a JOIN personel p ON p.sube_id = a.sube_id AND p.rol = 'personel'
WHERE a.durum = 'bakimda' ORDER BY a.arac_id, p.personel_id LIMIT 1 \gset

-- Bugünü kapsayan, gecikmemiş aktif kiralama (çakışma testi için)
SELECT k.kiralama_id AS dolu_kiralama, k.arac_id AS dolu_arac, p.personel_id AS dolu_personel
FROM kiralama k JOIN arac a USING (arac_id)
JOIN personel p ON p.sube_id = a.sube_id AND p.rol = 'personel'
WHERE k.durum = 'aktif' AND k.baslangic <= current_date AND k.bitis > current_date + 3
ORDER BY k.kiralama_id, p.personel_id LIMIT 1 \gset

-- Planlanan bitişi geçmiş, iade edilmemiş kiralama
SELECT k.kiralama_id AS geciken_kiralama, k.arac_id AS geciken_arac, p.personel_id AS geciken_personel
FROM kiralama k JOIN arac a USING (arac_id)
JOIN personel p ON p.sube_id = a.sube_id AND p.rol = 'personel'
WHERE k.durum = 'aktif' AND k.bitis < current_date
ORDER BY current_date - k.bitis DESC, k.kiralama_id, p.personel_id LIMIT 1 \gset

SELECT kiralama_id AS tamam_kiralama FROM kiralama WHERE durum = 'tamamlandi' ORDER BY kiralama_id LIMIT 1 \gset
-- CALL argümanında alt sorgu kullanılamadığı için km önceden alınır
SELECT baslangic_km AS dolu_km FROM kiralama WHERE kiralama_id = :dolu_kiralama \gset

\echo ''
\echo '=== Seçilen test nesneleri ==='
SELECT :arac AS arac, :'arac_plaka' AS plaka, :arac_km AS km, :personel AS personel_ist,
       :personel_ank AS personel_ank, :musteri AS musteri, :bakim_arac AS bakim_arac,
       :dolu_kiralama AS dolu_kiralama, :geciken_kiralama AS geciken_kiralama,
       :tamam_kiralama AS tamam_kiralama;


-- =============================================================
-- Senaryo 1: Başarılı kiralama → aynı gün iade (kredi kartı)
-- =============================================================
\echo ''
\echo '=== Senaryo 1: Başarılı kiralama (bugün + 10 gün, %10 indirim) → iade ==='
BEGIN;

CALL sp_kiralama_olustur(:arac, :musteri, :personel, current_date, current_date + 10, NULL) \gset

\echo '--- 1a) Oluşan kiralama: ücret ve km araçtan kopyalandı mı, araç kirada mı?'
SELECT k.kiralama_id, k.baslangic, k.bitis, k.durum,
       k.gunluk_ucret, a.gunluk_ucret AS arac_ucreti,
       k.toplam_ucret, round(10 * a.gunluk_ucret * 0.90, 2) AS beklenen_toplam,
       k.baslangic_km, a.durum AS arac_durumu,
       CASE WHEN k.gunluk_ucret = a.gunluk_ucret
             AND k.toplam_ucret = round(10 * a.gunluk_ucret * 0.90, 2)
             AND k.baslangic_km = :arac_km
             AND k.durum = 'aktif' AND a.durum = 'kirada'
            THEN 'OK' ELSE 'HATA' END AS sonuc
FROM kiralama k JOIN arac a USING (arac_id)
WHERE k.kiralama_id = :p_kiralama_id;

CALL sp_arac_iade(:p_kiralama_id, :arac_km + 850, 'kredi_karti', '4321');

\echo '--- 1b) İade sonrası: kiralama tamamlandı, ödeme alındı, araç müsait ve km güncel mi?'
SELECT k.kiralama_id, k.durum, k.iade_tarihi, k.iade_km, k.ceza_tutari,
       o.tutar AS odeme, o.yontem, o.kart_son4, a.km AS arac_km, a.durum AS arac_durumu,
       v.kalan_bakiye,
       CASE WHEN k.durum = 'tamamlandi' AND k.iade_tarihi = current_date AND k.ceza_tutari = 0
             AND o.tutar = k.toplam_ucret AND a.km = :arac_km + 850 AND a.durum = 'musait'
             AND v.kalan_bakiye = 0
            THEN 'OK' ELSE 'HATA' END AS sonuc
FROM kiralama k
JOIN arac a USING (arac_id)
JOIN odeme o ON o.kiralama_id = k.kiralama_id
JOIN v_odeme_ozeti v ON v.kiralama_id = k.kiralama_id
WHERE k.kiralama_id = :p_kiralama_id;

ROLLBACK;


-- =============================================================
-- Senaryo 2: Gecikmiş kiralamanın iadesi (Kural 6)
-- =============================================================
\echo ''
\echo '=== Senaryo 2: Gecikmiş kiralamanın iadesi — ceza = gecikme günü × tarihsel ücret × 1,5 ==='
BEGIN;

SELECT baslangic_km + 1200 AS geciken_iade_km FROM kiralama WHERE kiralama_id = :geciken_kiralama \gset
CALL sp_arac_iade(:geciken_kiralama, :geciken_iade_km, 'nakit');

SELECT k.kiralama_id, k.bitis, k.iade_tarihi, k.iade_tarihi - k.bitis AS gecikme_gun,
       k.gunluk_ucret, k.ceza_tutari,
       round((k.iade_tarihi - k.bitis) * k.gunluk_ucret * 1.5, 2) AS beklenen_ceza,
       v.odenen_tutar, v.beklenen_tutar, v.kalan_bakiye,
       CASE WHEN k.ceza_tutari = round((k.iade_tarihi - k.bitis) * k.gunluk_ucret * 1.5, 2)
             AND k.ceza_tutari > 0 AND v.kalan_bakiye = 0
            THEN 'OK' ELSE 'HATA' END AS sonuc
FROM kiralama k JOIN v_odeme_ozeti v USING (kiralama_id)
WHERE k.kiralama_id = :geciken_kiralama;

ROLLBACK;


-- =============================================================
-- Senaryo 3: 10.000 km bakım eşiği (Kural 9)
-- =============================================================
\echo ''
\echo '=== Senaryo 3: İadede bakım eşiği aşılıyor → araç bakımda ==='
BEGIN;

SELECT GREATEST(k.baslangic_km,
                COALESCE((SELECT max(b.bakim_km) FROM bakim b WHERE b.arac_id = k.arac_id), 0) + 10000)
       AS esik_km
FROM kiralama k WHERE k.kiralama_id = :dolu_kiralama \gset
CALL sp_arac_iade(:dolu_kiralama, :esik_km, 'havale');

SELECT k.kiralama_id, a.plaka, a.km, a.durum AS arac_durumu,
       CASE WHEN a.durum = 'bakimda' AND a.km = :esik_km THEN 'OK' ELSE 'HATA' END AS sonuc
FROM kiralama k JOIN arac a USING (arac_id)
WHERE k.kiralama_id = :dolu_kiralama;

\echo '--- Bakımdaki araç artık kiralanamaz (Kural 3):'
SELECT * FROM pg_temp.hata_testi('Bakıma giren araç', '55000',
    format('CALL sp_kiralama_olustur(%s, %s, %s, current_date + 1, current_date + 3)',
           :dolu_arac, :musteri, :dolu_personel));

ROLLBACK;


-- =============================================================
-- Senaryo 4: İleri tarihli kiralama → iptal → aynı tarihler yeniden açık
-- =============================================================
\echo ''
\echo '=== Senaryo 4: İleri tarihli kiralama → iptal (EXCLUDE iptali saymaz) ==='
BEGIN;

CALL sp_kiralama_olustur(:arac, :musteri, :personel, current_date + 20, current_date + 25, NULL) \gset
\set ileri_kiralama :p_kiralama_id

\echo '--- Başlangıç ileri tarihte olduğu için araç müsait kalmalı:'
SELECT a.durum AS arac_durumu, CASE WHEN a.durum = 'musait' THEN 'OK' ELSE 'HATA' END AS sonuc
FROM arac a WHERE a.arac_id = :arac;

\echo '--- Başlamamış kiralama iade alınamaz:'
SELECT * FROM pg_temp.hata_testi('Başlamamış kiralamayı iade', '55000',
    format('CALL sp_arac_iade(%s, %s, ''nakit'')', :ileri_kiralama, :arac_km + 100));

CALL sp_kiralama_iptal(:ileri_kiralama, 'Müşteri seyahatini erteledi');

SELECT k.kiralama_id, k.durum, k.iptal_nedeni,
       CASE WHEN k.durum = 'iptal' AND k.iptal_nedeni IS NOT NULL THEN 'OK' ELSE 'HATA' END AS sonuc
FROM kiralama k WHERE k.kiralama_id = :ileri_kiralama;

\echo '--- Aynı tarihler yeniden kiralanabilir:'
CALL sp_kiralama_olustur(:arac, :musteri, :personel, current_date + 20, current_date + 25, NULL) \gset
SELECT :p_kiralama_id AS yeni_kiralama, CASE WHEN :p_kiralama_id <> :ileri_kiralama THEN 'OK' ELSE 'HATA' END AS sonuc;

\echo '--- İptal edilmiş kiralama tekrar iptal edilemez:'
SELECT * FROM pg_temp.hata_testi('İptali tekrar iptal', '55000',
    format('CALL sp_kiralama_iptal(%s, ''deneme'')', :ileri_kiralama));

ROLLBACK;


-- =============================================================
-- Senaryo 5: yeni müşteri (sp_musteri_ekle) → hemen kiralama
-- =============================================================
\echo ''
\echo '=== 5) Yeni müşteri → kiralama ==='
BEGIN;
CALL sp_musteri_ekle('19999999980', ' Deneme ', 'Müşteri', (current_date - INTERVAL '30 years')::date,
                     '+90 532 123 45 67', 'TEST-YENI-1', (current_date - INTERVAL '5 years')::date,
                     'Deneme.Musteri@ornek.com', NULL) \gset
SELECT ad, telefon, email, kayit_tarihi,
       CASE WHEN ad = 'Deneme' AND telefon = '05321234567' AND email = 'deneme.musteri@ornek.com'
             AND kayit_tarihi = current_date THEN 'OK' ELSE 'HATA' END AS sonuc
FROM musteri WHERE musteri_id = :p_musteri_id;

\echo '--- Yeni müşteriye hemen kiralama yapılabilir:'
SELECT :p_musteri_id AS eklenen \gset
CALL sp_kiralama_olustur(:arac, :eklenen, :personel, current_date, current_date + 3, NULL) \gset
SELECT CASE WHEN musteri_id = :eklenen THEN 'OK' ELSE 'HATA' END AS sonuc
FROM kiralama WHERE kiralama_id = :p_kiralama_id;

\echo '--- E-posta isteğe bağlı; 21 yaş altı kaydedilir ama NOTICE ile bildirilir (Kural 2):'
CALL sp_musteri_ekle('19999999981', 'Genç', 'Müşteri', (current_date - INTERVAL '20 years')::date,
                     '05321234568', 'TEST-YENI-2', (current_date - INTERVAL '1 year')::date, '', NULL) \gset
SELECT CASE WHEN email IS NULL THEN 'OK' ELSE 'HATA' END AS sonuc FROM musteri WHERE musteri_id = :p_musteri_id;

SELECT h.*
FROM (VALUES
  ('Aynı TC no',      '23505', $t$'19999999980','A','B','1990-01-01','05321234567','TEST-X','2015-01-01'$t$),
  ('Aynı e-posta',    '23505', $t$'19999999982','A','B','1990-01-01','05321234567','TEST-X','2015-01-01','DENEME.musteri@ornek.com'$t$),
  ('Aynı ehliyet no', '23505', $t$'19999999982','A','B','1990-01-01','05321234567','TEST-YENI-1','2015-01-01'$t$),
  ('10 haneli TC no', '23514', $t$'1999999998','A','B','1990-01-01','05321234567','TEST-X','2015-01-01'$t$),
  ('Geçersiz e-posta','23514', $t$'19999999982','A','B','1990-01-01','05321234567','TEST-X','2015-01-01','eposta'$t$),
  ('18 yaşından önce ehliyet', '23514', $t$'19999999982','A','B','2000-01-01','05321234567','TEST-X','2015-01-01'$t$),
  ('Gelecekte ehliyet tarihi', '22023', $t$'19999999982','A','B','1990-01-01','05321234567','TEST-X',current_date + 1$t$),
  ('Eksik telefon hanesi', '22023', $t$'19999999982','A','B','1990-01-01','0532123','TEST-X','2015-01-01'$t$),
  ('Boş ad',          '22004', $t$'19999999982',' ','B','1990-01-01','05321234567','TEST-X','2015-01-01'$t$)
) AS v(t, kod, p)
CROSS JOIN LATERAL pg_temp.hata_testi(v.t, v.kod, format('CALL sp_musteri_ekle(%s)', v.p)) AS h;
ROLLBACK;


-- =============================================================
-- Hata durumları — her biri beklenen SQLSTATE ve mesajı vermeli
-- =============================================================
\echo ''
\echo '=== Hata durumları ==='
BEGIN;

-- Kural 2 testleri için geçici müşteriler (ROLLBACK ile silinir)
INSERT INTO musteri (tc_no, ad, soyad, dogum_tarihi, telefon, email, ehliyet_no, ehliyet_tarihi)
VALUES ('19999999990', 'Genç', 'Sürücü', current_date - INTERVAL '20 years', '05550000001',
        'genc.test@ornek.com', 'TEST-GENC', current_date - INTERVAL '20 years' + INTERVAL '18 years 1 month'),
       ('19999999991', 'Yeni', 'Ehliyetli', current_date - INTERVAL '35 years', '05550000002',
        'yeni.test@ornek.com', 'TEST-YENI', current_date - INTERVAL '1 year');
SELECT musteri_id AS genc_musteri FROM musteri WHERE ehliyet_no = 'TEST-GENC' \gset
SELECT musteri_id AS yeni_musteri FROM musteri WHERE ehliyet_no = 'TEST-YENI' \gset

SELECT h.*
FROM (VALUES
  -- sp_kiralama_olustur
  ('Çakışan tarih (Kural 1)', '23P01',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date, current_date + 3)', :dolu_arac, :musteri, :dolu_personel)),
  ('İade edilmemiş gecikmiş araç (Kural 1)', '23P01',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date + 1, current_date + 4)', :geciken_arac, :musteri, :geciken_personel)),
  ('21 yaş altı müşteri (Kural 2)', '23514',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date, current_date + 3)', :arac, :genc_musteri, :personel)),
  ('Yeni ehliyet (Kural 2)', '23514',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date, current_date + 3)', :arac, :yeni_musteri, :personel)),
  ('Başka şube personeli (Kural 7)', '42501',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date, current_date + 3)', :arac, :musteri, :personel_ank)),
  ('Muhasebe personeli kiralama yapamaz', '42501',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date, current_date + 3)', :arac, :musteri, :muhasebe)),
  ('Bakımdaki araç (Kural 3)', '55000',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date + 1, current_date + 3)', :bakim_arac, :musteri, :bakim_personel)),
  ('Geçmiş başlangıç tarihi', '22023',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date - 1, current_date + 3)', :arac, :musteri, :personel)),
  ('91 günlük kiralama (Kural 4)', '22023',
   format('CALL sp_kiralama_olustur(%s, %s, %s, current_date, current_date + 91)', :arac, :musteri, :personel)),
  ('Olmayan araç', 'P0002',
   format('CALL sp_kiralama_olustur(999999, %s, %s, current_date, current_date + 3)', :musteri, :personel)),
  ('Boş parametre', '22004',
   format('CALL sp_kiralama_olustur(%s, NULL, %s, current_date, current_date + 3)', :arac, :personel)),
  -- sp_arac_iade
  ('Km azalması (Kural 8)', '23514',
   format('CALL sp_arac_iade(%s, %s, ''nakit'')', :dolu_kiralama, :dolu_km - 1)),
  ('Zaten tamamlanmış kiralamayı iade', '55000',
   format('CALL sp_arac_iade(%s, 999999, ''nakit'')', :tamam_kiralama)),
  ('Olmayan kiralamayı iade', 'P0002',
   'CALL sp_arac_iade(999999, 1000, ''nakit'')'),
  ('Kredi kartında son 4 hane yok', '22023',
   format('CALL sp_arac_iade(%s, %s, ''kredi_karti'')', :dolu_kiralama, :dolu_km + 100)),
  ('Geçersiz ödeme yöntemi', '22023',
   format('CALL sp_arac_iade(%s, %s, ''cek'')', :dolu_kiralama, :dolu_km + 100)),
  -- sp_kiralama_iptal
  ('Başlamış kiralamayı iptal', '55000',
   format('CALL sp_kiralama_iptal(%s, ''deneme'')', :dolu_kiralama)),
  ('Tamamlanmış kiralamayı iptal', '55000',
   format('CALL sp_kiralama_iptal(%s, ''deneme'')', :tamam_kiralama)),
  ('İptal nedeni boş', '22004',
   format('CALL sp_kiralama_iptal(%s, ''  '')', :dolu_kiralama))
) AS v(t, kod, sql)
CROSS JOIN LATERAL pg_temp.hata_testi(v.t, v.kod, v.sql) AS h;

ROLLBACK;


-- =============================================================
-- Güvenlik ayarları
-- =============================================================
\echo ''
\echo '=== Güvenlik: SECURITY DEFINER, sabit search_path, PUBLIC EXECUTE yok ==='
SELECT p.proname,
       p.prosecdef                                   AS security_definer,
       p.proconfig                                   AS ayarlar,
       has_function_privilege('public', p.oid, 'EXECUTE') AS public_execute,
       CASE WHEN p.prosecdef
             AND p.proconfig @> ARRAY['search_path=public, pg_temp']
             AND NOT has_function_privilege('public', p.oid, 'EXECUTE')
            THEN 'OK' ELSE 'HATA' END                AS sonuc
FROM pg_proc p
WHERE p.prokind = 'p' AND p.pronamespace = 'public'::regnamespace
ORDER BY p.proname;
