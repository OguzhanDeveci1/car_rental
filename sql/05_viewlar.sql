-- =============================================================
-- Araç Kiralama Sistemi — View'lar
-- Raporlama ve sorgulama için görünümler (CREATE VIEW) ve
-- materialized view.
-- Veritabanı: PostgreSQL
-- =============================================================
--
-- İster 7 : En az 5 view. Bu dosyada 8 normal view:
--             v_musait_araclar, v_aktif_kiralamalar, v_geciken_iadeler,
--             v_bakimi_yaklasan_araclar, v_musteri_maskeli,
--             v_musteri_kiralama_gecmisi, v_odeme_ozeti, v_sube_aylik_gelir
-- İster 5 : Materialized view (mv_sube_aylik_gelir) + CONCURRENTLY
--           yenileme için UNIQUE index. Aynı sorgunun normal view hali
--           (v_sube_aylik_gelir) performans karşılaştırması içindir.
-- İster 9 : Maskeleme. v_musteri_maskeli ve v_musteri_kiralama_gecmisi ham
--           kimlik kolonlarını (tc_no, telefon, email, ehliyet_no,
--           dogum_tarihi) içermez.
--
-- Yetkiler ve RLS 08_roller_yetkiler.sql'de verilir. Buradaki "kullanan
-- rol" notları o adımın planıdır.
--
-- security_barrier değerlendirmesi:
--   security_barrier, kullanıcının sorguya eklediği koşulların (özellikle
--   sızdıran / leaky fonksiyonların) view'ın kendi WHERE'inden ÖNCE
--   çalışıp gizlenmesi gereken satırları görmesini engeller. Bu yalnızca
--   view bir güvenlik sınırı olarak satır ya da kolon gizliyorsa önemlidir.
--   * v_musteri_maskeli, v_musteri_kiralama_gecmisi: Personel müşteriyi
--     YALNIZCA bunlardan görecek; yani bunlar güvenlik sınırıdır. Şu an satır
--     süzmezler ve ham kolon içermezler, bu yüzden kesin bir sızıntı yolu
--     yoktur. Yine de ileride bir satır filtresi eklenirse açık oluşmasın
--     diye security_barrier = true verilir (savunma derinliği). Maliyeti
--     düşüktür: leakproof operatörlü koşullar (örn. musteri_id = 5) yine
--     view'ın içine itilir ve indeks kullanılabilir.
--   * Diğer view'lar: Raporlama amaçlıdır, bir şey gizlemezler. Satır
--     güvenliği temel tablolardaki RLS ile sağlanacaktır (08). RLS
--     politikaları zaten kullanıcı koşullarından önce uygulanır; bu yüzden
--     bu view'lara security_barrier gerekmez ve eklenmez (planlayıcının
--     koşulları serbestçe içeri itmesi performans için daha iyidir).
--   Not (08 için): View'lar varsayılan olarak SAHİBİNİN yetkisiyle çalışır
--   ve sahibi süper kullanıcı olduğunda RLS'i atlar. Şube bazlı süzülmesi
--   gereken view'lar 08'de security_invoker = true yapılacaktır. Bu view'lar
--   müşteri bilgisini v_musteri_maskeli üzerinden aldığından, invoker
--   olduklarında bile kullanıcıya musteri tablosunda yetki vermek gerekmez.
-- =============================================================


-- -------------------------------------------------------------
-- 5) v_musteri_maskeli
-- (Dosyada ilk tanımlanır: v_aktif_kiralamalar, v_geciken_iadeler ve
--  v_odeme_ozeti müşteri bilgisini musteri tablosundan değil bu view'dan
--  alır. Böylece o view'ları kullanan rollerin musteri tablosunda hiçbir
--  yetkiye ihtiyacı olmaz ve ham kimlik verisine hiçbir yoldan erişemezler.)
-- Amaç   : Müşteri bilgilerinin maskeli hali. Şube personeli müşterileri
--          YALNIZCA bu view'dan görür; musteri tablosuna doğrudan erişimi
--          olmayacaktır (08).
--          * tc_no, telefon, email → fn_maskele_* ile maskelenir.
--          * ehliyet_no tamamen gizlenir ('***').
--          * dogum_tarihi ve ehliyet_tarihi yerine yaş ve ehliyet yılı verilir;
--            personel Kural 2'yi ham tarihleri görmeden kontrol edebilir.
--          Ham kimlik kolonları bu view'da yer almaz.
-- Kullanan: rol_sube_personeli, app_kullanici
-- Güvenlik: security_barrier = true (dosya başındaki değerlendirmeye bakın).
--           View sahibinin yetkisiyle çalışır (security_invoker kapalı);
--           böylece kullanıcıya temel tabloda yetki vermeden maskeli veri sunulur.
-- İster  : 7, 9; Kural 2
-- -------------------------------------------------------------
CREATE VIEW v_musteri_maskeli
WITH (security_barrier = true)
AS
SELECT m.musteri_id,
       m.ad,
       m.soyad,
       fn_maskele_tc(m.tc_no)                                          AS tc_no_maskeli,
       fn_maskele_telefon(m.telefon)                                   AS telefon_maskeli,
       fn_maskele_email(m.email)                                       AS email_maskeli,
       '***'::text                                                     AS ehliyet_no,
       extract(year FROM age(current_date, m.dogum_tarihi))::int       AS yas,
       extract(year FROM age(current_date, m.ehliyet_tarihi))::int     AS ehliyet_yili,
       (m.dogum_tarihi   + INTERVAL '21 years' <= current_date
        AND m.ehliyet_tarihi + INTERVAL '2 years' <= current_date)     AS kiralayabilir,
       m.kayit_tarihi
FROM musteri m;

COMMENT ON VIEW v_musteri_maskeli IS
'İster 9: maskeli müşteri listesi. TC, telefon, e-posta maskeli; ehliyet no gizli; doğum tarihi yerine yaş. Ham kimlik kolonu içermez. security_barrier. Kullanan: şube personeli, uygulama.';


-- -------------------------------------------------------------
-- 1) v_musait_araclar
-- Amaç   : Bugün kiralanabilir araçların listesi (yeni kiralama ekranı).
--          Durumu 'musait' olan ve fn_arac_musait_mi'ye göre bugün
--          [bugün, yarın) aralığında meşgul olmayan araçlar. Fonksiyon
--          iptal dışı çakışmayı ve gecikmiş iadeyi de denetler; böylece
--          müsaitlik kuralı tek bir yerde tanımlı kalır.
-- Kullanan: rol_sube_personeli (kendi şubesi, RLS), app_kullanici, rol_yonetici
-- İster  : 7; Kural 1, 3
-- -------------------------------------------------------------
CREATE VIEW v_musait_araclar AS
SELECT a.arac_id,
       a.plaka,
       mr.ad          AS marka,
       mo.ad          AS model,
       mo.segment,
       mo.yakit_tipi,
       mo.vites,
       a.model_yili,
       a.km,
       a.gunluk_ucret,
       a.sube_id,
       s.ad           AS sube_adi,
       s.il
FROM arac a
JOIN model mo ON mo.model_id = a.model_id
JOIN marka mr ON mr.marka_id = mo.marka_id
JOIN sube  s  ON s.sube_id   = a.sube_id
WHERE a.durum = 'musait'
  AND fn_arac_musait_mi(a.arac_id, current_date, current_date + 1);

COMMENT ON VIEW v_musait_araclar IS
'Bugün kiralanabilir araçlar: durum musait ve bugün için çakışan/gecikmiş kiralaması yok. Kullanan: şube personeli, uygulama.';


-- -------------------------------------------------------------
-- 2) v_aktif_kiralamalar
-- Amaç   : Devam eden kiralamaların takibi. kalan_gun = bitis − bugün;
--          negatifse kiralama gecikmiştir.
-- Kullanan: rol_sube_personeli (kendi şubesi, RLS), rol_yonetici, app_kullanici
-- İster  : 7
-- -------------------------------------------------------------
CREATE VIEW v_aktif_kiralamalar AS
SELECT k.kiralama_id,
       k.musteri_id,
       mu.ad || ' ' || mu.soyad                AS musteri_ad_soyad,
       mu.telefon_maskeli                      AS musteri_telefon_maskeli,
       k.arac_id,
       a.plaka,
       mr.ad || ' ' || mo.ad                   AS marka_model,
       a.sube_id,
       s.ad                                    AS sube_adi,
       p.ad || ' ' || p.soyad                  AS personel_ad_soyad,
       k.baslangic,
       k.bitis,
       k.bitis - current_date                  AS kalan_gun,
       (k.bitis < current_date)                AS gecikmis,
       k.gunluk_ucret,
       k.toplam_ucret
FROM kiralama k
JOIN v_musteri_maskeli mu ON mu.musteri_id = k.musteri_id  -- ham musteri tablosu yerine
JOIN arac     a  ON a.arac_id      = k.arac_id
JOIN model    mo ON mo.model_id    = a.model_id
JOIN marka    mr ON mr.marka_id    = mo.marka_id
JOIN sube     s  ON s.sube_id      = a.sube_id
JOIN personel p  ON p.personel_id  = k.personel_id
WHERE k.durum = 'aktif';

COMMENT ON VIEW v_aktif_kiralamalar IS
'Devam eden kiralamalar; kalan_gun negatifse gecikmiş. Müşteri telefonu maskeli. Kullanan: şube personeli, yönetici, uygulama.';


-- -------------------------------------------------------------
-- 3) v_geciken_iadeler
-- Amaç   : Planlanan bitişi geçmiş ama iade edilmemiş kiralamalar.
--          Müşteriye ulaşmak için maskeli telefon ve bugün iade edilse
--          oluşacak tahmini ceza (fn_gecikme_cezasi, Kural 6) gösterilir.
-- Kullanan: rol_sube_personeli (kendi şubesi, RLS), rol_yonetici
-- İster  : 7; Kural 6
-- -------------------------------------------------------------
CREATE VIEW v_geciken_iadeler AS
SELECT k.kiralama_id,
       k.musteri_id,
       mu.ad || ' ' || mu.soyad                  AS musteri_ad_soyad,
       mu.telefon_maskeli                        AS musteri_telefon_maskeli,
       a.plaka,
       mr.ad || ' ' || mo.ad                     AS marka_model,
       a.sube_id,
       s.ad                                      AS sube_adi,
       k.baslangic,
       k.bitis,
       current_date - k.bitis                    AS gecikme_gun,
       k.gunluk_ucret,
       fn_gecikme_cezasi(k.kiralama_id, current_date) AS tahmini_ceza
FROM kiralama k
JOIN v_musteri_maskeli mu ON mu.musteri_id = k.musteri_id  -- ham musteri tablosu yerine
JOIN arac    a  ON a.arac_id     = k.arac_id
JOIN model   mo ON mo.model_id   = a.model_id
JOIN marka   mr ON mr.marka_id   = mo.marka_id
JOIN sube    s  ON s.sube_id     = a.sube_id
WHERE k.durum = 'aktif'
  AND k.bitis < current_date;

COMMENT ON VIEW v_geciken_iadeler IS
'Bitişi geçmiş, iade edilmemiş kiralamalar; gecikme günü ve bugüne kadarki tahmini ceza (fn_gecikme_cezasi). Kullanan: şube personeli, yönetici.';


-- -------------------------------------------------------------
-- 4) v_bakimi_yaklasan_araclar
-- Amaç   : Kural 9 (her 10.000 km'de bakım) için bakım planlama listesi.
--          Son bakım km'sinden bu yana 9.000 km veya daha fazla yol yapmış
--          araçlar. Hiç bakım kaydı yoksa aracın km'sinin tamamı esas alınır.
--          bakima_kalan_km negatifse bakım gecikmiştir. Filodan çıkarılmış
--          ('pasif') araçlar listelenmez.
-- Kullanan: rol_yonetici, rol_sube_personeli (kendi şubesi, RLS)
-- İster  : 7; Kural 9
-- -------------------------------------------------------------
CREATE VIEW v_bakimi_yaklasan_araclar AS
SELECT a.arac_id,
       a.plaka,
       mr.ad || ' ' || mo.ad                       AS marka_model,
       a.durum,
       a.sube_id,
       s.ad                                        AS sube_adi,
       a.km,
       b.son_bakim_km,
       b.son_bakim_tarihi,
       a.km - COALESCE(b.son_bakim_km, 0)          AS son_bakimdan_beri_km,
       10000 - (a.km - COALESCE(b.son_bakim_km, 0)) AS bakima_kalan_km,
       CASE WHEN a.km - COALESCE(b.son_bakim_km, 0) >= 10000
            THEN 'gecikmiş' ELSE 'yaklaşıyor' END  AS bakim_durumu
FROM arac a
JOIN model mo ON mo.model_id = a.model_id
JOIN marka mr ON mr.marka_id = mo.marka_id
JOIN sube  s  ON s.sube_id   = a.sube_id
LEFT JOIN (
    SELECT arac_id, max(bakim_km) AS son_bakim_km, max(bakim_tarihi) AS son_bakim_tarihi
    FROM bakim
    GROUP BY arac_id
) b ON b.arac_id = a.arac_id
WHERE a.durum <> 'pasif'
  AND a.km - COALESCE(b.son_bakim_km, 0) >= 9000;

COMMENT ON VIEW v_bakimi_yaklasan_araclar IS
'Kural 9: son bakımdan beri 9.000+ km yapmış araçlar ve bakıma kalan km (negatifse gecikmiş). Pasif araçlar hariç. Kullanan: yönetici, şube personeli.';


-- -------------------------------------------------------------
-- 6) v_musteri_kiralama_gecmisi
-- Amaç   : Müşteri bazında kiralama özeti (CRM / sadakat).
--          İptal edilen kiralamalar sayılara ve harcamaya katılmaz, ayrıca
--          gösterilir. Harcama = toplam_ucret + ceza_tutari (aktifler dahil,
--          sözleşme tutarı). Hiç kiralaması olmayan müşteriler de 0
--          değerleriyle listelenir. Kimlik bilgileri maskelidir.
-- Kullanan: rol_yonetici, rol_sube_personeli, app_kullanici
-- Güvenlik: security_barrier = true (maskeli kimlik içerdiği için).
-- İster  : 7, 9
-- -------------------------------------------------------------
CREATE VIEW v_musteri_kiralama_gecmisi
WITH (security_barrier = true)
AS
SELECT m.musteri_id,
       m.ad || ' ' || m.soyad                         AS musteri_ad_soyad,
       fn_maskele_tc(m.tc_no)                         AS tc_no_maskeli,
       fn_maskele_telefon(m.telefon)                  AS telefon_maskeli,
       COALESCE(o.kiralama_sayisi, 0)                 AS kiralama_sayisi,
       COALESCE(o.iptal_sayisi, 0)                    AS iptal_sayisi,
       COALESCE(o.toplam_harcama, 0)                  AS toplam_harcama,
       o.son_kiralama_tarihi,
       o.en_cok_segment
FROM musteri m
LEFT JOIN (
    SELECT k.musteri_id,
           count(*) FILTER (WHERE k.durum <> 'iptal')                          AS kiralama_sayisi,
           count(*) FILTER (WHERE k.durum =  'iptal')                          AS iptal_sayisi,
           sum(k.toplam_ucret + k.ceza_tutari) FILTER (WHERE k.durum <> 'iptal') AS toplam_harcama,
           max(k.baslangic) FILTER (WHERE k.durum <> 'iptal')                  AS son_kiralama_tarihi,
           mode() WITHIN GROUP (ORDER BY mo.segment)
               FILTER (WHERE k.durum <> 'iptal')                               AS en_cok_segment
    FROM kiralama k
    JOIN arac  a  ON a.arac_id   = k.arac_id
    JOIN model mo ON mo.model_id = a.model_id
    GROUP BY k.musteri_id
) o ON o.musteri_id = m.musteri_id;

COMMENT ON VIEW v_musteri_kiralama_gecmisi IS
'Müşteri bazında kiralama sayısı, iptal sayısı, toplam harcama, son kiralama ve en çok kiralanan segment; kimlik maskeli. security_barrier. Kullanan: yönetici, şube personeli, uygulama.';


-- -------------------------------------------------------------
-- 7) v_odeme_ozeti
-- Amaç   : Muhasebe için kiralama bazında tahsilat durumu.
--          beklenen_tutar = toplam_ucret + ceza_tutari, odenen_tutar =
--          ödemelerin toplamı, kalan_bakiye = fark. İptal edilen
--          kiralamalar tahsilat beklenmediği için listelenmez.
--          Aktif kiralamaların ödemesi iadede alındığı için bakiyeleri açıktır.
-- Kullanan: rol_muhasebe, rol_yonetici
-- İster  : 7
-- -------------------------------------------------------------
CREATE VIEW v_odeme_ozeti AS
SELECT k.kiralama_id,
       k.durum                                       AS kiralama_durumu,
       a.sube_id,
       s.ad                                          AS sube_adi,
       a.plaka,
       k.musteri_id,
       mu.ad || ' ' || mu.soyad                      AS musteri_ad_soyad,
       k.baslangic,
       k.iade_tarihi,
       k.toplam_ucret,
       k.ceza_tutari,
       k.toplam_ucret + k.ceza_tutari                AS beklenen_tutar,
       COALESCE(o.odenen, 0)::numeric(12,2)          AS odenen_tutar,
       k.toplam_ucret + k.ceza_tutari - COALESCE(o.odenen, 0) AS kalan_bakiye,
       COALESCE(o.odeme_sayisi, 0)                   AS odeme_sayisi,
       o.son_odeme_zamani,
       CASE WHEN COALESCE(o.odenen, 0) = 0                          THEN 'odenmedi'
            WHEN COALESCE(o.odenen, 0) < k.toplam_ucret + k.ceza_tutari THEN 'kismi'
            WHEN COALESCE(o.odenen, 0) = k.toplam_ucret + k.ceza_tutari THEN 'odendi'
            ELSE 'fazla_odeme' END                   AS odeme_durumu
FROM kiralama k
JOIN arac    a  ON a.arac_id     = k.arac_id
JOIN sube    s  ON s.sube_id     = a.sube_id
JOIN v_musteri_maskeli mu ON mu.musteri_id = k.musteri_id  -- ham musteri tablosu yerine
LEFT JOIN (
    SELECT kiralama_id, sum(tutar) AS odenen, count(*) AS odeme_sayisi,
           max(odeme_zamani) AS son_odeme_zamani
    FROM odeme
    GROUP BY kiralama_id
) o ON o.kiralama_id = k.kiralama_id
WHERE k.durum <> 'iptal';

COMMENT ON VIEW v_odeme_ozeti IS
'Kiralama bazında beklenen tutar (toplam + ceza), ödenen, kalan bakiye ve ödeme durumu. İptaller hariç. Kullanan: muhasebe, yönetici.';


-- -------------------------------------------------------------
-- 8a) v_sube_aylik_gelir (normal view)
-- Amaç   : Şube × ay gelir raporu. Gelir, kiralamanın başladığı aya
--          yazılır; tutar = toplam_ucret + ceza_tutari. İptaller hariçtir,
--          aktif kiralamalar sözleşme tutarıyla dahildir.
--          Her sorguda ~50.000 kiralamayı yeniden toplar; materialized
--          halinin (8b) önce/sonra karşılaştırması bu view ile yapılır.
-- Kullanan: rol_yonetici, rol_muhasebe
-- İster  : 7, 5 (karşılaştırma tabanı)
-- -------------------------------------------------------------
CREATE VIEW v_sube_aylik_gelir AS
SELECT a.sube_id,
       s.ad                                            AS sube_adi,
       date_trunc('month', k.baslangic)::date          AS ay,
       count(*)                                        AS kiralama_sayisi,
       sum(k.toplam_ucret + k.ceza_tutari)             AS toplam_gelir,
       round(avg(k.bitis - k.baslangic), 2)            AS ort_kiralama_suresi,
       round(avg(k.gunluk_ucret), 2)                   AS ort_gunluk_ucret
FROM kiralama k
JOIN arac a ON a.arac_id = k.arac_id
JOIN sube s ON s.sube_id = a.sube_id
WHERE k.durum <> 'iptal'
GROUP BY a.sube_id, s.ad, date_trunc('month', k.baslangic);

COMMENT ON VIEW v_sube_aylik_gelir IS
'Şube × ay: kiralama sayısı, gelir (toplam + ceza), ortalama süre ve günlük ücret. Her sorguda yeniden hesaplanır; mv_sube_aylik_gelir ile karşılaştırma için. Kullanan: yönetici, muhasebe.';


-- -------------------------------------------------------------
-- 8b) mv_sube_aylik_gelir (materialized view)
-- Amaç   : v_sube_aylik_gelir'in sonucunun diskte saklanan hali. Rapor
--          sorgusu 50.000 satırı toplamak yerine ~200 satırlık hazır
--          sonucu okur. Veri, yenilenene kadar sabit kalır.
--          Tanım doğrudan v_sube_aylik_gelir'den alınır; böylece iki
--          sorgu her zaman aynıdır (tek kaynak).
-- Yenileme: REFRESH MATERIALIZED VIEW CONCURRENTLY mv_sube_aylik_gelir;
--          CONCURRENTLY, yenileme sırasında okumaları kilitlemez ama
--          sonucu satır satır eşleştirebilmek için en az bir UNIQUE index
--          ister: uq_mv_sube_aylik_gelir (sube_id, ay).
-- Kullanan: rol_yonetici, rol_muhasebe (raporlar)
-- İster  : 5 (materialized view), 7
-- -------------------------------------------------------------
CREATE MATERIALIZED VIEW mv_sube_aylik_gelir AS
SELECT sube_id, sube_adi, ay, kiralama_sayisi, toplam_gelir,
       ort_kiralama_suresi, ort_gunluk_ucret
FROM v_sube_aylik_gelir
WITH DATA;

CREATE UNIQUE INDEX uq_mv_sube_aylik_gelir ON mv_sube_aylik_gelir (sube_id, ay);

COMMENT ON MATERIALIZED VIEW mv_sube_aylik_gelir IS
'İster 5: v_sube_aylik_gelir sonucunun saklanan hali. UNIQUE (sube_id, ay) index sayesinde REFRESH MATERIALIZED VIEW CONCURRENTLY desteklenir. Kullanan: yönetici, muhasebe.';
