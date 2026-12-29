-- =============================================================
-- Araç Kiralama Sistemi — Test Verisi
-- Performans testleri için büyük ve gerçekçi örnek veri.
-- Veritabanı: PostgreSQL
-- =============================================================
--
-- Tüm veri SQL ile üretilir (generate_series, random(), diziler);
-- dış dosya kullanılmaz. setseed(0.42) sayesinde her kurulumda aynı
-- rastgele sayı dizisi, dolayısıyla aynı veri oluşur. Tarihler
-- current_date'e göre kurulduğu için kurulum gününe göre kayar
-- ("son 3 yıl", "bugünü kapsayan aktif kiralamalar").
--
-- Miktarlar (yaklaşık):
--   sube 6 · personel ~30 · marka 13 · model 41 · arac 200
--   musteri 10.000 · kiralama ~50.000 · odeme ~65.000 · bakim ~2.500
--
-- Bu dosya fonksiyon ve procedure'lerden (04, 06) önce çalışır. Bu yüzden
-- iş kurallarını kendisi sağlar ve 02'deki kısıtlar (EXCLUDE dahil) açıkken
-- yüklenir; kurala aykırı tek bir satır kurulumu durdurur.
--   Kural 1  : Her aracın kiralamaları zaman sırasıyla, çakışmadan üretilir.
--   Kural 2  : Kiralamalar yalnızca pencere başında 21 yaşını ve 2 yıllık
--              ehliyeti doldurmuş, o tarihte kayıtlı müşterilere atanır.
--   Kural 4  : Süre 1–35 gün.
--   Kural 5  : toplam_ucret = gün × günlük ücret × (1 − indirim).
--   Kural 6  : ceza_tutari = gecikme günü × günlük ücret × 1,5.
--   Kural 7  : Kiralamayı aracın şubesindeki bir personel yapar.
--   Kural 8  : Km değerleri kiralamalar boyunca artarak ilerler.
--   Kural 9  : Her 10.000 km eşiği geçildiğinde bakım kaydı oluşur.
--   Kural 10 : Kiralamadaki günlük ücret, o yılın fiyat listesinden alınır.
--              Fiyatlar her yıl başında güncellenmiş kabul edilir (yıllık
--              ~%33 artış): geçmiş yıllardaki kiralamalar daha düşük
--              fiyatlıdır, bu yıl başlayanlar aracın güncel fiyatıyla aynıdır.
--
-- Yardımcı tablolar ve fonksiyonlar TEMP'tir (pg_temp); oturum bitince
-- kendiliğinden silinir, public şemasında iz bırakmaz.
-- =============================================================

SET client_min_messages = warning;
-- Paralel plan, random() çağrılarının sırasını değiştirebilir; kapatılır.
SET max_parallel_workers_per_gather = 0;

DO $$ BEGIN PERFORM setseed(0.42); END $$;


-- =============================================================
-- 0) Yardımcılar
-- =============================================================

-- [alt, ust] aralığında rastgele tamsayı
CREATE FUNCTION pg_temp.rastgele(alt INTEGER, ust INTEGER) RETURNS INTEGER
LANGUAGE sql VOLATILE AS $$ SELECT alt + floor(random() * (ust - alt + 1))::int $$;

-- Diziden rastgele eleman
CREATE FUNCTION pg_temp.sec(dizi TEXT[]) RETURNS TEXT
LANGUAGE sql VOLATILE AS $$ SELECT dizi[1 + floor(random() * cardinality(dizi))::int] $$;

-- Türkçe karakterleri ASCII'ye çevirip küçük harfe dönüştürür (e-posta için)
CREATE FUNCTION pg_temp.ascii_kucuk(metin TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$ SELECT lower(translate(metin, 'ÇĞİÖŞÜçğıöşü', 'CGIOSUcgiosu')) $$;

-- Referans tarihler: bugün ve 3 yıllık veri penceresinin başı
CREATE TEMP TABLE t_param AS
SELECT current_date                               AS bugun,
       (current_date - INTERVAL '3 years')::date  AS pencere_bas;

-- Ad, soyad ve renk dizileri
CREATE TEMP TABLE t_dizi AS
SELECT
    ARRAY['Ahmet','Mehmet','Mustafa','Ali','Hüseyin','Hasan','İbrahim','İsmail','Osman','Yusuf',
          'Murat','Ömer','Emre','Burak','Can','Kerem','Mert','Eren','Emir','Arda',
          'Kaan','Serkan','Volkan','Onur','Barış','Tolga','Cem','Oğuz','Furkan','Enes'] AS erkek,
    ARRAY['Ayşe','Fatma','Emine','Hatice','Zeynep','Elif','Meryem','Şerife','Sultan','Hanife',
          'Merve','Büşra','Esra','Özlem','Gizem','Selin','Ece','Defne','Ebru','Derya',
          'Seda','Gamze','Tuğba','Pınar','Aslı','Burcu','Ceren','İrem','Nur','Damla'] AS kadin,
    ARRAY['Yılmaz','Kaya','Demir','Şahin','Çelik','Yıldız','Yıldırım','Öztürk','Aydın','Özdemir',
          'Arslan','Doğan','Kılıç','Aslan','Çetin','Kara','Koç','Kurt','Özkan','Şimşek',
          'Polat','Özcan','Korkmaz','Çakır','Erdoğan','Yavuz','Can','Acar','Şen','Aktaş',
          'Güler','Yalçın','Güneş','Bozkurt','Bulut','Keskin','Ünal','Turan','Gül','Özer',
          'Işık','Kaplan','Avcı','Sarı','Tekin','Taş','Köse','Yüksel','Ateş','Aksoy'] AS soyad,
    ARRAY['Beyaz','Beyaz','Beyaz','Siyah','Siyah','Gri','Gri','Gümüş','Lacivert','Kırmızı',
          'Mavi','Füme'] AS renk,
    -- Plakalarda kullanılan harfler (Ç, Ğ, İ, Ö, Ş, Ü, Q, W, X kullanılmaz)
    ARRAY['A','B','C','D','E','F','G','H','J','K','L','M','N','P','R','S','T','U','V','Y','Z'] AS harf,
    -- Mobil operatör önekleri (05XX)
    ARRAY['530','531','532','533','535','536','537','538','539','541','542','543',
          '544','545','546','505','506','507','551','552','553','554','555'] AS gsm;


-- =============================================================
-- 1) Şubeler (6)
-- Adresler gerçekçi biçimdedir ancak kapı numaraları ve telefonlar kurgusaldır.
-- =============================================================
INSERT INTO sube (ad, il, adres, telefon) VALUES
    ('İstanbul Kadıköy Şubesi',   'İstanbul', 'Caferağa Mah. Moda Cad. No:42, Kadıköy',            '0216 345 67 80'),
    ('Ankara Çankaya Şubesi',     'Ankara',   'Kızılay Mah. Atatürk Blv. No:118, Çankaya',         '0312 418 22 50'),
    ('İzmir Alsancak Şubesi',     'İzmir',    'Kültür Mah. Cumhuriyet Blv. No:65, Konak',          '0232 463 18 90'),
    ('Antalya Havalimanı Şubesi', 'Antalya',  'Yenigöl Mah. Havalimanı Cad. No:7, Muratpaşa',      '0242 330 45 12'),
    ('Bursa Nilüfer Şubesi',      'Bursa',    'Fethiye Mah. Mudanya Yolu Cad. No:210, Nilüfer',    '0224 441 76 30'),
    ('Trabzon Merkez Şubesi',     'Trabzon',  'Kemerkaya Mah. Kahramanmaraş Cad. No:15, Ortahisar', '0462 321 90 44');

-- Şube başına plaka il kodu ve araç sayısı (toplam 200)
CREATE TEMP TABLE t_sube_bilgi AS
SELECT s.sube_id, v.plaka_kodu, v.arac_sayisi
FROM sube s
JOIN (VALUES ('İstanbul', '34', 60), ('Ankara',  '06', 40), ('İzmir',   '35', 35),
             ('Antalya',  '07', 30), ('Bursa',   '16', 20), ('Trabzon', '61', 15))
     AS v(il, plaka_kodu, arac_sayisi) ON v.il = s.il;


-- =============================================================
-- 2) Personel (şube başına 4–6)
-- Her şubenin 1. kişisi şube yöneticisidir; İstanbul'un 2. kişisi muhasebecidir;
-- diğerleri 'personel' rolündedir. Her personelin bir veritabanı kullanıcısı
-- vardır (db_kullanici); roller 08'de bu kolondan oluşturulur:
--   yonetici1       → İstanbul yöneticisi
--   muhasebe1       → İstanbul muhasebecisi
--   yonetici_<il>   → diğer şubelerin yöneticileri (yonetici_ank, yonetici_izm ...)
--   personel_<il>   → şubedeki ilk 'personel' (personel_ist, personel_ank ...)
--   personel_<il>N  → şubedeki N. 'personel' (personel_ist2, personel_ist3 ...)
--   <il>: ist, ank, izm, ant, bur, tra
-- Ön yüzün giriş listesi (app/lib/auth/kullanicilar.ts) bu adlarla aynı olmalıdır.
-- İşe giriş tarihleri veri penceresinden öncedir.
-- =============================================================
CREATE TEMP TABLE t_sube_kisi AS
SELECT sube_id, il, pg_temp.rastgele(4, 6) AS kisi_sayisi
FROM sube ORDER BY sube_id;

INSERT INTO personel (sube_id, ad, soyad, rol, db_kullanici, ise_giris_tarihi)
SELECT s.sube_id,
       CASE WHEN random() < 0.5 THEN pg_temp.sec(d.erkek) ELSE pg_temp.sec(d.kadin) END,
       pg_temp.sec(d.soyad),
       CASE WHEN i = 1                       THEN 'yonetici'
            WHEN s.il = 'İstanbul' AND i = 2 THEN 'muhasebe'
            ELSE 'personel' END,
       CASE WHEN s.il = 'İstanbul' AND i = 1 THEN 'yonetici1'
            WHEN s.il = 'İstanbul' AND i = 2 THEN 'muhasebe1'
            WHEN i = 1                       THEN 'yonetici_' || kod.kisa
            -- İlk personelin numarası yoktur; sonrakiler 2, 3, ... alır.
            -- İstanbul'da 2. kişi muhasebeci olduğu için sıra bir kayar.
            ELSE 'personel_' || kod.kisa
                 || COALESCE(NULLIF(i - CASE WHEN s.il = 'İstanbul' THEN 2 ELSE 1 END, 1)::text, '')
       END,
       DATE '2012-01-01' + pg_temp.rastgele(0, 4100)
FROM t_sube_kisi s
JOIN (VALUES ('İstanbul', 'ist'), ('Ankara', 'ank'), ('İzmir', 'izm'),
             ('Antalya', 'ant'), ('Bursa', 'bur'), ('Trabzon', 'tra')) AS kod(il, kisa) ON kod.il = s.il
CROSS JOIN generate_series(1, s.kisi_sayisi) AS i
CROSS JOIN t_dizi d
ORDER BY s.sube_id, i;

-- Kiralama yapabilecek personel ('personel' rolü), şube başına dizi olarak
CREATE TEMP TABLE t_personel_dizi AS
SELECT sube_id, array_agg(personel_id ORDER BY personel_id) AS idler
FROM personel WHERE rol = 'personel'
GROUP BY sube_id;


-- =============================================================
-- 3) Markalar (13) ve modeller (41)
-- =============================================================
INSERT INTO marka (ad) VALUES
    ('Renault'), ('Fiat'), ('Toyota'), ('Volkswagen'), ('Hyundai'), ('BMW'), ('Mercedes-Benz'),
    ('Ford'), ('Peugeot'), ('Honda'), ('Dacia'), ('Tesla'), ('Skoda');

INSERT INTO model (marka_id, ad, yakit_tipi, vites, segment)
SELECT m.marka_id, v.ad, v.yakit_tipi, v.vites, v.segment
FROM (VALUES
    ('Renault',       'Clio',        'benzin',   'manuel',   'ekonomi'),
    ('Renault',       'Megane',      'dizel',    'otomatik', 'orta'),
    ('Renault',       'Captur',      'benzin',   'otomatik', 'suv'),
    ('Fiat',          'Egea',        'dizel',    'manuel',   'ekonomi'),
    ('Fiat',          'Egea Cross',  'benzin',   'otomatik', 'orta'),
    ('Fiat',          '500e',        'elektrik', 'otomatik', 'ekonomi'),
    ('Toyota',        'Yaris',       'hibrit',   'otomatik', 'ekonomi'),
    ('Toyota',        'Corolla',     'hibrit',   'otomatik', 'orta'),
    ('Toyota',        'C-HR',        'hibrit',   'otomatik', 'suv'),
    ('Toyota',        'RAV4',        'hibrit',   'otomatik', 'suv'),
    ('Volkswagen',    'Polo',        'benzin',   'manuel',   'ekonomi'),
    ('Volkswagen',    'Passat',      'dizel',    'otomatik', 'orta'),
    ('Volkswagen',    'Tiguan',      'dizel',    'otomatik', 'suv'),
    ('Volkswagen',    'ID.4',        'elektrik', 'otomatik', 'suv'),
    ('Hyundai',       'i20',         'benzin',   'manuel',   'ekonomi'),
    ('Hyundai',       'Elantra',     'benzin',   'otomatik', 'orta'),
    ('Hyundai',       'Tucson',      'hibrit',   'otomatik', 'suv'),
    ('BMW',           '320i',        'benzin',   'otomatik', 'premium'),
    ('BMW',           '520d',        'dizel',    'otomatik', 'premium'),
    ('BMW',           'X3',          'dizel',    'otomatik', 'suv'),
    ('Mercedes-Benz', 'C 200',       'benzin',   'otomatik', 'premium'),
    ('Mercedes-Benz', 'E 220 d',     'dizel',    'otomatik', 'premium'),
    ('Mercedes-Benz', 'GLC 220 d',   'dizel',    'otomatik', 'suv'),
    ('Ford',          'Focus',       'benzin',   'manuel',   'orta'),
    ('Ford',          'Puma',        'hibrit',   'otomatik', 'suv'),
    ('Ford',          'Kuga',        'dizel',    'otomatik', 'suv'),
    ('Peugeot',       '208',         'benzin',   'manuel',   'ekonomi'),
    ('Peugeot',       '308',         'dizel',    'otomatik', 'orta'),
    ('Peugeot',       '2008',        'benzin',   'otomatik', 'suv'),
    ('Peugeot',       '3008',        'dizel',    'otomatik', 'suv'),
    ('Honda',         'City',        'benzin',   'otomatik', 'ekonomi'),
    ('Honda',         'Civic',       'benzin',   'otomatik', 'orta'),
    ('Honda',         'CR-V',        'hibrit',   'otomatik', 'suv'),
    ('Dacia',         'Sandero',     'benzin',   'manuel',   'ekonomi'),
    ('Dacia',         'Jogger',      'benzin',   'manuel',   'orta'),
    ('Dacia',         'Duster',      'dizel',    'manuel',   'suv'),
    ('Tesla',         'Model 3',     'elektrik', 'otomatik', 'premium'),
    ('Tesla',         'Model Y',     'elektrik', 'otomatik', 'suv'),
    ('Skoda',         'Octavia',     'dizel',    'otomatik', 'orta'),
    ('Skoda',         'Superb',      'dizel',    'otomatik', 'premium'),
    ('Skoda',         'Kodiaq',      'dizel',    'otomatik', 'suv')
) AS v(marka, ad, yakit_tipi, vites, segment)
JOIN marka m ON m.ad = v.marka
ORDER BY m.marka_id, v.ad;

-- Filo dağılımı için ağırlıklı model havuzu: ekonomi modelleri 6, orta 4,
-- suv ve premium 2 kez yer alır (filonun ~%39'u ekonomi, ~%9'u premium).
CREATE TEMP TABLE t_model_havuz AS
SELECT array_agg(model_id ORDER BY model_id, i) AS idler
FROM model
CROSS JOIN LATERAL generate_series(1, CASE segment WHEN 'ekonomi' THEN 6 WHEN 'orta' THEN 4 ELSE 2 END) AS i;


-- =============================================================
-- 4) Araç planı (200)
-- Araçların ~%85'i 3 yıllık pencerenin başından beri filodadır (model yılı
-- pencereden 1–4 yıl önce, km'si yaşına göre). Kalanı pencere içinde
-- sıfır km'ye yakın katılır. Gerçek arac tablosuna, km ve durum
-- kiralamalardan hesaplandıktan sonra (bölüm 9) yazılır.
-- =============================================================
CREATE TEMP TABLE t_arac_ham AS
SELECT row_number() OVER (ORDER BY b.sube_id, i)::int AS arac_no,
       b.sube_id,
       b.plaka_kodu,
       h.idler[1 + floor(random() * cardinality(h.idler))::int] AS model_id,
       pg_temp.sec(d.renk) AS renk,
       CASE WHEN random() < 0.3
            THEN pg_temp.sec(d.harf) || pg_temp.sec(d.harf)
            ELSE pg_temp.sec(d.harf) || pg_temp.sec(d.harf) || pg_temp.sec(d.harf) END AS harfler,
       random() AS r_tam, random() AS r_giris, random() AS r_yil,
       random() AS r_km0, random() AS r_ucret, random() AS r_kmgun
FROM t_sube_bilgi b
CROSS JOIN generate_series(1, b.arac_sayisi) AS i
CROSS JOIN t_model_havuz h
CROSS JOIN t_dizi d
ORDER BY b.sube_id, i;

CREATE TEMP TABLE t_arac AS
WITH a AS (
    SELECT h.*, m.segment, m.yakit_tipi,
           (h.r_tam < 0.85) AS tam_pencere,
           CASE WHEN h.r_tam < 0.85
                THEN p.pencere_bas + floor(h.r_giris * 21)::int
                ELSE p.pencere_bas + 60 + floor(h.r_giris * 900)::int END AS filo_giris,
           extract(year FROM p.pencere_bas)::int AS pencere_yili
    FROM t_arac_ham h
    JOIN model m USING (model_id)
    CROSS JOIN t_param p
), b AS (
    SELECT a.*,
           CASE WHEN tam_pencere
                THEN pencere_yili - 1 - floor(r_yil * 4)::int
                ELSE extract(year FROM filo_giris)::int - (r_yil < 0.3)::int END AS model_yili
    FROM a
)
SELECT arac_no, sube_id, model_id, segment, yakit_tipi, renk, tam_pencere, filo_giris, model_yili,
       -- Plaka: il kodu + 2–3 harf + 3 hane. Hane kısmı (arac_no*343 mod 900)+100;
       -- 343 ile 900 aralarında asal olduğundan bu bir permütasyondur ve
       -- plakalar kesinlikle tekildir.
       plaka_kodu || ' ' || harfler || ' ' || ((arac_no * 343) % 900 + 100) AS plaka,
       -- Pencere başındaki km
       CASE WHEN tam_pencere
            THEN round((pencere_yili - model_yili + 0.5) * (15000 + r_km0 * 10000))::int
            ELSE floor(r_km0 * 5000)::int END AS km0,
       -- Güncel günlük ücret, segmente göre, 50 TL'ye yuvarlanmış
       round(CASE segment
                 WHEN 'ekonomi' THEN  900 + r_ucret * 600
                 WHEN 'orta'    THEN 1500 + r_ucret * 1000
                 WHEN 'premium' THEN 3000 + r_ucret * 3000
                 ELSE                2500 + r_ucret * 1500 END / 50)::numeric * 50 AS gunluk_ucret,
       -- Aracın kirada geçen gün başına ortalama km'si (yılda ~20–35 bin km)
       40 + r_kmgun * 60 AS km_gun_ort
FROM b;


-- =============================================================
-- 5) Müşteriler (10.000)
-- =============================================================
CREATE TEMP TABLE t_musteri_ham AS
SELECT n,
       CASE WHEN random() < 0.5 THEN pg_temp.sec(d.erkek) ELSE pg_temp.sec(d.kadin) END AS ad,
       pg_temp.sec(d.soyad) AS soyad,
       pg_temp.rastgele(18, 75) AS yas,
       pg_temp.rastgele(0, 364) AS yas_gun,
       random() AS r_ehliyet,
       random() AS r_kayit,
       random() AS r_email,
       pg_temp.sec(ARRAY['example.com', 'example.net', 'example.org']) AS alan_adi,
       '0' || pg_temp.sec(d.gsm) || ' ' || pg_temp.rastgele(200, 999) || ' '
           || lpad(pg_temp.rastgele(0, 99)::text, 2, '0') || ' '
           || lpad(pg_temp.rastgele(0, 99)::text, 2, '0') AS telefon,
       lpad(pg_temp.rastgele(0, 99)::text, 2, '0') AS tc_son2
FROM generate_series(1, 10000) AS n
CROSS JOIN t_dizi d
ORDER BY n;

INSERT INTO musteri (musteri_id, tc_no, ad, soyad, dogum_tarihi, telefon, email,
                     ehliyet_no, ehliyet_tarihi, kayit_tarihi)
OVERRIDING SYSTEM VALUE   -- toplu yükleme: id'ler planla eşleşsin diye açıkça verilir
SELECT n,
       -- TC: ilk 9 hane (n*7^10 + 12345678) mod 9e8 + 1e8 → 0 ile başlamaz; 7^10 ile
       -- 9e8 aralarında asal olduğundan n'ye göre permütasyondur, yani tekildir.
       -- Son 2 hane rastgele.
       ((n::bigint * 282475249 + 12345678) % 900000000 + 100000000)::text || tc_son2,
       ad, soyad, dogum, telefon,
       -- ~%5 müşterinin e-postası yok (NULL); diğerleri n ekiyle tekil.
       CASE WHEN r_email < 0.05 THEN NULL
            ELSE pg_temp.ascii_kucuk(ad) || '.' || pg_temp.ascii_kucuk(soyad) || n || '@' || alan_adi END,
       -- Ehliyet no: (n*7^7) mod 1e6; 7^7 ile 1e6 aralarında asal, n < 1e6 için tekil
       lpad(((n::bigint * 823543) % 1000000)::text, 6, '0'),
       ehliyet,
       kayit_bas + floor(r_kayit * (bugun - kayit_bas + 1))::int
FROM (
    SELECT x.*, GREATEST(x.ehliyet, (x.bugun - INTERVAL '5 years')::date) AS kayit_bas
    FROM (
        SELECT m.*, p.bugun, d.dogum,
               -- Ehliyet: 18. yaş gününden bugüne kadar, erken yıllara ağırlıklı
               d.on_sekiz + floor(m.r_ehliyet ^ 2 * (p.bugun - d.on_sekiz + 1))::int AS ehliyet
        FROM t_musteri_ham m
        CROSS JOIN t_param p
        CROSS JOIN LATERAL (
            SELECT (p.bugun - make_interval(years => m.yas))::date - m.yas_gun AS dogum
        ) d0
        CROSS JOIN LATERAL (
            SELECT d0.dogum, (d0.dogum + INTERVAL '18 years')::date AS on_sekiz
        ) d
    ) x
) y
ORDER BY n;

-- Kiralama yapabilecek müşteri havuzu (Kural 2): pencere başında 21 yaşını
-- doldurmuş ve ehliyeti en az 2 yıllık olanlar. Kayıt tarihine göre
-- sıralanır; böylece bir tarihte kayıtlı olanlar havuzun bir ön ekidir.
CREATE TEMP TABLE t_havuz AS
SELECT row_number() OVER (ORDER BY m.kayit_tarihi, m.musteri_id)::int AS sira,
       m.musteri_id, m.kayit_tarihi
FROM musteri m CROSS JOIN t_param p
WHERE m.dogum_tarihi   + INTERVAL '21 years' <= p.pencere_bas
  AND m.ehliyet_tarihi + INTERVAL '2 years'  <= p.pencere_bas;

-- Her gün için o güne kadar kayıt olmuş havuz müşterisi sayısı
CREATE TEMP TABLE t_takvim AS
SELECT g.gun,
       COALESCE(max(h.son_sira) OVER (ORDER BY g.gun), 0) AS kayitli_sayi
FROM (SELECT generate_series((p.bugun - INTERVAL '5 years')::date, p.bugun, INTERVAL '1 day')::date AS gun
      FROM t_param p) g
LEFT JOIN (SELECT kayit_tarihi, max(sira) AS son_sira FROM t_havuz GROUP BY kayit_tarihi) h
       ON h.kayit_tarihi = g.gun;


-- =============================================================
-- 6) Kiralama takvimi (~50.000)
-- Her araç için filoya girişinden bugüne kadar ardışık kiralamalar üretilir:
--   boşluk  : önceki iadeden sonra bekleme (%75 aynı gün, %20 1 gün, %5 2–4 gün)
--   süre    : %60 1–2 gün, %28 3–5, %10 7–10, %2 30–35 gün
--   iptal   : %3. İptal edilen kiralama aracı meşgul etmez; sonraki kiralama
--             aynı aralıkta başlayabilir (EXCLUDE'daki WHERE durum<>'iptal').
--   gecikme : iptal olmayanların %10'u 1–4 gün geç iade edilir. Sonraki
--             kiralama gerçek iade gününden sonra başlar.
-- Başlangıç = filo girişi + önceki kiralamaların doluluk toplamı (pencere
-- fonksiyonu SUM OVER) + boşluk. Böylece aralıklar sıralı ve çakışmasızdır.
-- =============================================================
CREATE TEMP TABLE t_kir_ham AS
SELECT a.arac_no, k,
       random() AS r_bosluk, random() AS r_bosluk2,
       random() AS r_sure,   random() AS r_sure2,
       random() AS r_iptal,  random() AS r_gec, random() AS r_gec2,
       random() AS r_km,     random() AS r_musteri, random() AS r_personel,
       random() AS r_odeme,  random() AS r_odeme2
FROM t_arac a
CROSS JOIN generate_series(1, 400) AS k
ORDER BY a.arac_no, k;

CREATE TEMP TABLE t_kir AS
WITH x AS (
    SELECT h.arac_no, h.k, h.r_musteri, h.r_personel, h.r_odeme, h.r_odeme2,
           a.filo_giris,
           a.km_gun_ort * (0.6 + 0.8 * h.r_km) AS km_gun,
           (h.r_iptal < 0.03) AS iptal,
           CASE WHEN h.r_bosluk < 0.75 THEN 0
                WHEN h.r_bosluk < 0.95 THEN 1
                ELSE 2 + floor(h.r_bosluk2 * 3)::int END AS bosluk,
           CASE WHEN h.r_sure < 0.60 THEN  1 + floor(h.r_sure2 * 2)::int
                WHEN h.r_sure < 0.88 THEN  3 + floor(h.r_sure2 * 3)::int
                WHEN h.r_sure < 0.98 THEN  7 + floor(h.r_sure2 * 4)::int
                ELSE                      30 + floor(h.r_sure2 * 6)::int END AS sure,
           h.r_gec, h.r_gec2
    FROM t_kir_ham h JOIN t_arac a USING (arac_no)
), y AS (
    SELECT x.*,
           CASE WHEN NOT iptal AND r_gec < 0.10 THEN 1 + floor(r_gec2 * 4)::int ELSE 0 END AS gec
    FROM x
), z AS (
    SELECT y.*,
           CASE WHEN iptal THEN bosluk ELSE bosluk + sure + gec END AS doluluk
    FROM y
), t AS (
    SELECT z.*,
           filo_giris + (SUM(doluluk) OVER (PARTITION BY arac_no ORDER BY k) - doluluk)::int + bosluk AS baslangic
    FROM z
)
SELECT arac_no, k, iptal, gec, km_gun, r_musteri, r_personel, r_odeme, r_odeme2,
       baslangic,
       baslangic + sure       AS bitis,
       baslangic + sure + gec AS iade_plan
FROM t;

-- Gelecekte başlayacak kiralamalar atılır.
DELETE FROM t_kir t USING t_param p WHERE t.baslangic > p.bugun;

-- 3 araç filodan çıkarılmış ('pasif'): son 60 gündür kiralanmıyor.
CREATE TEMP TABLE t_pasif AS
SELECT arac_no FROM t_arac WHERE tam_pencere ORDER BY random() LIMIT 3;

DELETE FROM t_kir t USING t_pasif ps, t_param p
WHERE t.arac_no = ps.arac_no AND t.baslangic > p.bugun - 60;

-- Bugünü kapsayan kiralama: başlamış ve (planlanan) iadesi bugün ya da sonra.
-- Araçların ~%65'inde bu kiralama 'aktif' kalır (araç 'kirada'); diğerlerinde
-- atılır ve araç bugün müsaittir. Sonrasındaki satırlar da atılır.
CREATE TEMP TABLE t_kapsayan AS
SELECT DISTINCT ON (t.arac_no) t.arac_no, t.k
FROM t_kir t CROSS JOIN t_param p
WHERE NOT t.iptal AND t.iade_plan >= p.bugun
ORDER BY t.arac_no, t.k;

ALTER TABLE t_kapsayan ADD COLUMN kirada BOOLEAN;
UPDATE t_kapsayan SET kirada = (random() < 0.65);

DELETE FROM t_kir t USING t_kapsayan s
WHERE t.arac_no = s.arac_no
  AND (t.k > s.k OR (t.k = s.k AND NOT s.kirada));

ALTER TABLE t_kir ADD COLUMN durum TEXT;
UPDATE t_kir t
SET durum = CASE
        WHEN t.iptal THEN 'iptal'
        WHEN EXISTS (SELECT 1 FROM t_kapsayan s
                     WHERE s.arac_no = t.arac_no AND s.k = t.k AND s.kirada) THEN 'aktif'
        ELSE 'tamamlandi' END;

-- Geciken iade senaryosu: aktif kiralamaların ~%30'unun bitiş tarihi 1–3 gün
-- önceye çekilir (araç hâlâ müşteride). Başka gecikmeler doğal olarak da oluşur.
UPDATE t_kir t
SET bitis = GREATEST(t.baslangic + 1, p.bugun - pg_temp.rastgele(1, 3))
FROM t_param p
WHERE t.durum = 'aktif' AND t.baslangic <= p.bugun - 3 AND random() < 0.30;


-- =============================================================
-- 7) Ücret, ceza ve km hesapları
-- =============================================================
CREATE TEMP TABLE t_kir2 AS
WITH f AS (
    SELECT t.*, a.sube_id, a.km0,
           -- Kural 10: o yılın fiyat listesi (her yıl başında ~%33 zam; 1/0,75)
           round(a.gunluk_ucret
                 * power(0.75, extract(year FROM p.bugun) - extract(year FROM t.baslangic))
                 / 10) * 10 AS fiyat,
           (t.bitis - t.baslangic) AS gun,
           -- Yalnızca tamamlanan kiralamada araç yol yapmış sayılır
           CASE WHEN t.durum = 'tamamlandi'
                THEN round((t.iade_plan - t.baslangic) * t.km_gun)::int
                ELSE 0 END AS yol
    FROM t_kir t
    JOIN t_arac a USING (arac_no)
    CROSS JOIN t_param p
)
SELECT f.*,
       -- Kural 5: 7+ gün %10, 30+ gün %20 indirim
       round(gun * fiyat * (1 - CASE WHEN gun >= 30 THEN 0.20
                                     WHEN gun >= 7  THEN 0.10
                                     ELSE 0 END), 2) AS toplam,
       CASE WHEN durum = 'tamamlandi' THEN iade_plan END AS iade_tarihi,
       -- Kural 6: gecikme günü × günlük ücret × 1,5
       CASE WHEN durum = 'tamamlandi' AND gec > 0 THEN round(gec * fiyat * 1.5, 2) ELSE 0 END AS ceza,
       -- Kural 8: başlangıç km = pencere başı km + önceki kiralamalarda yapılan yol
       (km0 + COALESCE(SUM(yol) OVER (PARTITION BY arac_no ORDER BY k
                                      ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0))::int AS baslangic_km
FROM f;


-- =============================================================
-- 8) Bakım planı (Kural 9)
-- a) Pencere öncesi: aracın pencere başındaki km'sine kadar her 10.000 km
--    için bir bakım, model yılından filoya girişe kadar zamana yayılmış.
-- b) Pencere içi: dönüşünde bir 10.000 km eşiğini geçen her kiralamanın
--    iade gününde bakım yapılır (bakim_km = iade km'si).
-- Böylece her aracın güncel km'si ile son bakım km'si arasındaki fark
-- 10.000'den küçük kalır; yani bakım gecikmiş araç yoktur.
-- =============================================================
CREATE TEMP TABLE t_bakim AS
SELECT a.arac_no,
       d0 + ((a.filo_giris - 10 - d0) * i * 10000 / a.km0) AS bakim_tarihi,
       LEAST(i * 10000 + pg_temp.rastgele(0, 600), a.km0)  AS bakim_km,
       NULL::int AS kaynak_k
FROM t_arac a
CROSS JOIN LATERAL (SELECT make_date(a.model_yili, 1, 15) AS d0) d
CROSS JOIN LATERAL generate_series(1, a.km0 / 10000) AS i
ORDER BY a.arac_no, i;

INSERT INTO t_bakim (arac_no, bakim_tarihi, bakim_km, kaynak_k)
SELECT arac_no, iade_tarihi, baslangic_km + yol, k
FROM t_kir2
WHERE durum = 'tamamlandi'
  AND (baslangic_km + yol) / 10000 > baslangic_km / 10000
ORDER BY arac_no, k;

-- Bakımdaki araçlar (en fazla 5): son 20 gün içinde iade edilip 10.000 km
-- eşiğini geçmiş, henüz bakıma alınmış ama bakım kaydı girilmemiş araçlar.
-- Bu araçların eşik sonrası kiralamaları ve son bakım kaydı atılır; böylece
-- "km − son bakım km ≥ 10.000" olur ve araç 'bakimda' durumuna uygun düşer.
CREATE TEMP TABLE t_bakimda AS
WITH son AS (
    SELECT DISTINCT ON (arac_no) arac_no, kaynak_k, bakim_tarihi, bakim_km
    FROM t_bakim ORDER BY arac_no, bakim_km DESC
)
SELECT s.arac_no, s.kaynak_k
FROM son s CROSS JOIN t_param p
WHERE s.kaynak_k IS NOT NULL
  AND s.bakim_tarihi >= p.bugun - 20
  AND s.bakim_km - COALESCE((SELECT max(b.bakim_km) FROM t_bakim b
                             WHERE b.arac_no = s.arac_no AND b.bakim_km < s.bakim_km), 0) >= 10000
  AND s.arac_no NOT IN (SELECT arac_no FROM t_pasif)
  AND s.arac_no NOT IN (SELECT arac_no FROM t_kir2 WHERE durum = 'aktif')
ORDER BY random()
LIMIT 5;

DELETE FROM t_kir2 t USING t_bakimda b WHERE t.arac_no = b.arac_no AND t.k > b.kaynak_k;
DELETE FROM t_bakim t USING t_bakimda b WHERE t.arac_no = b.arac_no AND t.kaynak_k >= b.kaynak_k;


-- =============================================================
-- 9) Araçlar: son km ve durum
-- =============================================================
INSERT INTO arac (arac_id, model_id, sube_id, plaka, model_yili, renk, km, gunluk_ucret, durum)
OVERRIDING SYSTEM VALUE
SELECT a.arac_no, a.model_id, a.sube_id, a.plaka, a.model_yili, a.renk,
       a.km0 + COALESCE((SELECT sum(t.yol) FROM t_kir2 t WHERE t.arac_no = a.arac_no), 0),
       a.gunluk_ucret,
       CASE WHEN a.arac_no IN (SELECT arac_no FROM t_pasif)   THEN 'pasif'
            WHEN a.arac_no IN (SELECT arac_no FROM t_bakimda) THEN 'bakimda'
            WHEN EXISTS (SELECT 1 FROM t_kir2 t WHERE t.arac_no = a.arac_no AND t.durum = 'aktif') THEN 'kirada'
            ELSE 'musait' END
FROM t_arac a
ORDER BY a.arac_no;


-- =============================================================
-- 10) Kiralamalar
-- kiralama_id başlangıç tarihine göre kronolojik verilir.
-- Müşteri: kiralama gününde kayıtlı havuz müşterilerinden rastgele biri.
-- Personel: aracın şubesindeki 'personel' rolündeki çalışanlardan biri (Kural 7).
-- =============================================================
CREATE TEMP TABLE t_kir3 AS
SELECT row_number() OVER (ORDER BY t.baslangic, t.arac_no, t.k)::int AS kiralama_id, t.*
FROM t_kir2 t;

INSERT INTO kiralama (kiralama_id, arac_id, musteri_id, personel_id, baslangic, bitis,
                      iade_tarihi, baslangic_km, iade_km, gunluk_ucret, toplam_ucret,
                      ceza_tutari, durum, olusturma_zamani)
OVERRIDING SYSTEM VALUE
SELECT t.kiralama_id,
       t.arac_no,
       h.musteri_id,
       pd.idler[1 + floor(t.r_personel * cardinality(pd.idler))::int],
       t.baslangic,
       t.bitis,
       t.iade_tarihi,
       t.baslangic_km,
       CASE WHEN t.durum = 'tamamlandi' THEN t.baslangic_km + t.yol END,
       t.fiyat,
       t.toplam,
       t.ceza,
       t.durum,
       -- Sözleşme, başlangıçtan 1–5 gün önce mesai saatleri içinde oluşturulmuş
       ((t.baslangic - pg_temp.rastgele(1, 5)) + make_interval(mins => pg_temp.rastgele(540, 1140)))
           AT TIME ZONE 'Europe/Istanbul'
FROM t_kir3 t
JOIN t_takvim tk        ON tk.gun = t.baslangic
JOIN t_havuz h          ON h.sira = 1 + floor(t.r_musteri * tk.kayitli_sayi)::int
JOIN t_personel_dizi pd ON pd.sube_id = t.sube_id
ORDER BY t.kiralama_id;


-- =============================================================
-- 11) Ödemeler (yalnızca tamamlanan kiralamalar)
-- Toplamları her zaman toplam_ucret + ceza_tutari'na eşittir:
--   * Ceza varsa: kiralama tutarı başlangıçta, ceza iade gününde ödenir.
--   * Ceza yoksa: %70 tek ödeme (başlangıçta), %30 ikiye bölünmüş
--     (%30–70'i başlangıçta, kalanı iadede).
-- Yöntem: %60 kredi kartı (kart_son4 dolu), %25 nakit, %15 havale.
-- =============================================================
CREATE TEMP TABLE t_odeme AS
SELECT t.kiralama_id, v.sira, v.tutar, v.tarih
FROM t_kir3 t
CROSS JOIN LATERAL (VALUES
    (1, CASE WHEN t.ceza > 0 OR t.r_odeme >= 0.3 THEN t.toplam
             ELSE round(t.toplam * (0.3 + 0.4 * t.r_odeme2)::numeric, 2) END,
        t.baslangic),
    (2, CASE WHEN t.ceza > 0      THEN t.ceza
             WHEN t.r_odeme < 0.3 THEN t.toplam - round(t.toplam * (0.3 + 0.4 * t.r_odeme2)::numeric, 2) END,
        t.iade_tarihi)
) AS v(sira, tutar, tarih)
WHERE t.durum = 'tamamlandi' AND v.tutar IS NOT NULL
ORDER BY t.kiralama_id, v.sira;

ALTER TABLE t_odeme ADD COLUMN r_yontem DOUBLE PRECISION;
UPDATE t_odeme SET r_yontem = random();

INSERT INTO odeme (kiralama_id, tutar, odeme_zamani, yontem, kart_son4)
SELECT kiralama_id, tutar,
       (tarih + make_interval(mins => pg_temp.rastgele(540, 1140))) AT TIME ZONE 'Europe/Istanbul',
       yontem,
       CASE WHEN yontem = 'kredi_karti' THEN lpad(pg_temp.rastgele(0, 9999)::text, 4, '0') END
FROM (
    SELECT o.*,
           CASE WHEN r_yontem < 0.60 THEN 'kredi_karti'
                WHEN r_yontem < 0.85 THEN 'nakit'
                ELSE 'havale' END AS yontem
    FROM t_odeme o
) x
ORDER BY kiralama_id, sira;


-- =============================================================
-- 12) Bakım kayıtları
-- Her 4. eşik büyük bakım, her 2. eşik orta bakım, diğerleri küçük bakım.
-- Maliyet: segment tabanı × bakım türü × yakıt (elektrikli daha ucuz)
--          × o yılın fiyat seviyesi × ±%10.
-- =============================================================
INSERT INTO bakim (arac_id, bakim_tarihi, bakim_km, aciklama, maliyet)
SELECT b.arac_no, b.bakim_tarihi, b.bakim_km,
       CASE WHEN a.yakit_tipi = 'elektrik'
                THEN 'Periyodik bakım: fren, lastik ve batarya kontrolü, yazılım güncellemesi'
            WHEN (b.bakim_km / 10000) % 4 = 0
                THEN 'Büyük bakım: motor yağı, tüm filtreler, fren balatası ve triger kontrolü'
            WHEN (b.bakim_km / 10000) % 2 = 0
                THEN 'Periyodik bakım: motor yağı, yağ, hava ve polen filtresi değişimi'
            ELSE 'Periyodik bakım: motor yağı ve yağ filtresi değişimi' END,
       round(
           CASE a.segment WHEN 'ekonomi' THEN 3000 WHEN 'orta' THEN 4500
                          WHEN 'suv' THEN 6000 ELSE 9000 END
           * CASE WHEN (b.bakim_km / 10000) % 4 = 0 THEN 1.8
                  WHEN (b.bakim_km / 10000) % 2 = 0 THEN 1.3 ELSE 1 END
           * CASE WHEN a.yakit_tipi = 'elektrik' THEN 0.6 ELSE 1 END
           * power(0.75, extract(year FROM p.bugun) - extract(year FROM b.bakim_tarihi))
           * (0.9 + 0.2 * random())::numeric, 2)
FROM t_bakim b
JOIN t_arac a USING (arac_no)
CROSS JOIN t_param p
ORDER BY b.arac_no, b.bakim_tarihi, b.bakim_km;


-- =============================================================
-- 13) Kapanış
-- Id'ler açıkça verilen tablolarda IDENTITY sayaçları ileri alınır;
-- aksi halde sonraki INSERT'ler mevcut id'lerle çakışırdı.
-- =============================================================
DO $$
BEGIN
    PERFORM setval(pg_get_serial_sequence('musteri',  'musteri_id'),  (SELECT max(musteri_id)  FROM musteri));
    PERFORM setval(pg_get_serial_sequence('arac',     'arac_id'),     (SELECT max(arac_id)     FROM arac));
    PERFORM setval(pg_get_serial_sequence('kiralama', 'kiralama_id'), (SELECT max(kiralama_id) FROM kiralama));
END $$;

-- Planlayıcı istatistiklerini güncelle (performans ölçümleri için önemli)
ANALYZE;
