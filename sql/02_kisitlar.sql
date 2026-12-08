-- =============================================================
-- Araç Kiralama Sistemi — Kısıtlar
-- PRIMARY KEY, FOREIGN KEY, UNIQUE, CHECK ve EXCLUDE kısıtları.
-- Veritabanı: PostgreSQL
-- =============================================================
--
-- İster 3 : Anahtar ve veri bütünlüğü stratejisi
--           * Vekil PK'ler (IDENTITY), doğal anahtarlar UNIQUE ile aday anahtar.
--           * Tüm FK'ler ON DELETE RESTRICT: kayıtlar fiziksel olarak silinmez
--             (araç 'pasif', kiralama 'iptal' yapılır). PK'ler değişmediği için
--             ON UPDATE kuralına gerek yoktur (varsayılan NO ACTION).
-- İster 4 : En az 3 türde en az 5 kısıt. Bu dosyada 6 tür bulunur:
--           PRIMARY KEY, FOREIGN KEY, UNIQUE, CHECK, EXCLUDE
--           (+ 01_tablolar.sql'deki NOT NULL / DEFAULT)
--
-- Adlandırma: pk_, fk_, uq_, chk_, ex_ önekleri.
-- =============================================================


-- EXCLUDE kısıtında INTEGER kolonu (arac_id) gist indeksinde "=" ile
-- karşılaştırabilmek için gerekir. (Kural 1)
CREATE EXTENSION IF NOT EXISTS btree_gist;


-- =============================================================
-- 1) PRIMARY KEY — İster 3, İster 4 (PK)
-- =============================================================
ALTER TABLE sube     ADD CONSTRAINT pk_sube     PRIMARY KEY (sube_id);
ALTER TABLE personel ADD CONSTRAINT pk_personel PRIMARY KEY (personel_id);
ALTER TABLE marka    ADD CONSTRAINT pk_marka    PRIMARY KEY (marka_id);
ALTER TABLE model    ADD CONSTRAINT pk_model    PRIMARY KEY (model_id);
ALTER TABLE arac     ADD CONSTRAINT pk_arac     PRIMARY KEY (arac_id);
ALTER TABLE musteri  ADD CONSTRAINT pk_musteri  PRIMARY KEY (musteri_id);
ALTER TABLE kiralama ADD CONSTRAINT pk_kiralama PRIMARY KEY (kiralama_id);
ALTER TABLE odeme    ADD CONSTRAINT pk_odeme    PRIMARY KEY (odeme_id);
ALTER TABLE bakim    ADD CONSTRAINT pk_bakim    PRIMARY KEY (bakim_id);


-- =============================================================
-- 2) UNIQUE — Doğal (aday) anahtarlar. İster 3, İster 4 (UNIQUE)
-- =============================================================
ALTER TABLE sube     ADD CONSTRAINT uq_sube_ad               UNIQUE (ad);
ALTER TABLE personel ADD CONSTRAINT uq_personel_db_kullanici UNIQUE (db_kullanici);  -- NULL'lar birbirini engellemez
ALTER TABLE marka    ADD CONSTRAINT uq_marka_ad              UNIQUE (ad);
ALTER TABLE model    ADD CONSTRAINT uq_model_marka_ad        UNIQUE (marka_id, ad);  -- bileşik aday anahtar
ALTER TABLE arac     ADD CONSTRAINT uq_arac_plaka            UNIQUE (plaka);
ALTER TABLE musteri  ADD CONSTRAINT uq_musteri_tc_no         UNIQUE (tc_no);
ALTER TABLE musteri  ADD CONSTRAINT uq_musteri_email         UNIQUE (email);
ALTER TABLE musteri  ADD CONSTRAINT uq_musteri_ehliyet_no    UNIQUE (ehliyet_no);


-- =============================================================
-- 3) FOREIGN KEY — İster 3, İster 4 (FK)
-- Hepsi ON DELETE RESTRICT: bağlı kaydı olan satır silinemez.
-- =============================================================
ALTER TABLE personel ADD CONSTRAINT fk_personel_sube
    FOREIGN KEY (sube_id) REFERENCES sube (sube_id) ON DELETE RESTRICT;

ALTER TABLE model ADD CONSTRAINT fk_model_marka
    FOREIGN KEY (marka_id) REFERENCES marka (marka_id) ON DELETE RESTRICT;

ALTER TABLE arac ADD CONSTRAINT fk_arac_model
    FOREIGN KEY (model_id) REFERENCES model (model_id) ON DELETE RESTRICT;

ALTER TABLE arac ADD CONSTRAINT fk_arac_sube
    FOREIGN KEY (sube_id) REFERENCES sube (sube_id) ON DELETE RESTRICT;

ALTER TABLE kiralama ADD CONSTRAINT fk_kiralama_arac
    FOREIGN KEY (arac_id) REFERENCES arac (arac_id) ON DELETE RESTRICT;

ALTER TABLE kiralama ADD CONSTRAINT fk_kiralama_musteri
    FOREIGN KEY (musteri_id) REFERENCES musteri (musteri_id) ON DELETE RESTRICT;

ALTER TABLE kiralama ADD CONSTRAINT fk_kiralama_personel
    FOREIGN KEY (personel_id) REFERENCES personel (personel_id) ON DELETE RESTRICT;

ALTER TABLE odeme ADD CONSTRAINT fk_odeme_kiralama
    FOREIGN KEY (kiralama_id) REFERENCES kiralama (kiralama_id) ON DELETE RESTRICT;

ALTER TABLE bakim ADD CONSTRAINT fk_bakim_arac
    FOREIGN KEY (arac_id) REFERENCES arac (arac_id) ON DELETE RESTRICT;


-- =============================================================
-- 4) CHECK — İster 4 (CHECK)
-- CHECK ifadeleri yalnızca satırın kendi alanlarına bakar ve zamana
-- bağlı değildir (current_date kullanılmaz; bkz. Kural 2).
-- =============================================================

-- ---- Değer listeleri ----
ALTER TABLE personel ADD CONSTRAINT chk_personel_rol
    CHECK (rol IN ('yonetici', 'personel', 'muhasebe'));

ALTER TABLE model ADD CONSTRAINT chk_model_yakit_tipi
    CHECK (yakit_tipi IN ('benzin', 'dizel', 'hibrit', 'elektrik'));
ALTER TABLE model ADD CONSTRAINT chk_model_vites
    CHECK (vites IN ('manuel', 'otomatik'));
ALTER TABLE model ADD CONSTRAINT chk_model_segment
    CHECK (segment IN ('ekonomi', 'orta', 'premium', 'suv'));

ALTER TABLE arac ADD CONSTRAINT chk_arac_durum
    CHECK (durum IN ('musait', 'kirada', 'bakimda', 'pasif'));

ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_durum
    CHECK (durum IN ('aktif', 'tamamlandi', 'iptal'));

ALTER TABLE odeme ADD CONSTRAINT chk_odeme_yontem
    CHECK (yontem IN ('nakit', 'kredi_karti', 'havale'));

-- ---- arac ----
ALTER TABLE arac ADD CONSTRAINT chk_arac_gunluk_ucret_pozitif
    CHECK (gunluk_ucret > 0);
ALTER TABLE arac ADD CONSTRAINT chk_arac_km_negatif_degil
    CHECK (km >= 0);
ALTER TABLE arac ADD CONSTRAINT chk_arac_model_yili
    CHECK (model_yili BETWEEN 1990 AND 2100);

-- ---- musteri ----
-- TC kimlik no: 11 hane, 0 ile başlamaz.
ALTER TABLE musteri ADD CONSTRAINT chk_musteri_tc_no
    CHECK (tc_no ~ '^[1-9][0-9]{10}$');
-- Basit e-posta biçim kontrolü (NULL serbest).
ALTER TABLE musteri ADD CONSTRAINT chk_musteri_email
    CHECK (email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$');
-- Ehliyet 18 yaşından önce alınamaz. Satır içi ve zamandan bağımsız olduğu
-- için CHECK'e uygundur. Kural 2'nin (21 yaş / 2 yıllık ehliyet) yerini
-- tutmaz; o kontrol kiralama anına göre procedure'de yapılır.
ALTER TABLE musteri ADD CONSTRAINT chk_musteri_ehliyet_yasi
    CHECK (ehliyet_tarihi >= dogum_tarihi + INTERVAL '18 years');

-- ---- kiralama ----
-- Kural 4: süre en az 1, en fazla 90 gün.
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_sure
    CHECK (bitis - baslangic BETWEEN 1 AND 90);
-- Kural 8: iadede km azalamaz (NULL = henüz iade edilmedi).
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_iade_km
    CHECK (iade_km IS NULL OR iade_km >= baslangic_km);
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_baslangic_km
    CHECK (baslangic_km >= 0);
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_iade_tarihi
    CHECK (iade_tarihi IS NULL OR iade_tarihi >= baslangic);
-- Durum ile iade bilgileri tutarlı olmalı: yalnızca 'tamamlandi' kiralamanın
-- iade tarihi ve iade km'si vardır; ikisi birlikte dolu ya da birlikte boştur.
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_tamamlandi_iade
    CHECK (
        (iade_tarihi IS NULL) = (iade_km IS NULL)
        AND (durum = 'tamamlandi') = (iade_tarihi IS NOT NULL)
    );
-- İptal nedeni yalnızca iptal edilen kiralamada bulunabilir. Eski iptallerde
-- neden kaydı olmayabileceği için iptalde zorunlu tutulmaz; zorunluluk
-- sp_kiralama_iptal içinde denetlenir.
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_iptal_nedeni
    CHECK (iptal_nedeni IS NULL OR durum = 'iptal');
-- Kural 10: kopyalanan günlük ücret pozitif olmalı.
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_gunluk_ucret_pozitif
    CHECK (gunluk_ucret > 0);
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_toplam_ucret_negatif_degil
    CHECK (toplam_ucret >= 0);
-- Kural 6: ceza negatif olamaz.
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_ceza_negatif_degil
    CHECK (ceza_tutari >= 0);

-- ---- odeme ----
ALTER TABLE odeme ADD CONSTRAINT chk_odeme_tutar_pozitif
    CHECK (tutar > 0);
-- Kredi kartında son 4 hane zorunlu ve 4 rakam; diğer yöntemlerde boş.
ALTER TABLE odeme ADD CONSTRAINT chk_odeme_kart_son4
    CHECK (
        (yontem = 'kredi_karti' AND kart_son4 ~ '^[0-9]{4}$')
        OR (yontem <> 'kredi_karti' AND kart_son4 IS NULL)
    );

-- ---- bakim ----
ALTER TABLE bakim ADD CONSTRAINT chk_bakim_km_negatif_degil
    CHECK (bakim_km >= 0);
ALTER TABLE bakim ADD CONSTRAINT chk_bakim_maliyet_negatif_degil
    CHECK (maliyet >= 0);


-- =============================================================
-- 5) EXCLUDE — Kural 1, İster 4 (EXCLUDE)
-- Aynı araç için iptal edilmemiş iki kiralamanın tarih aralıkları kesişemez.
--   * Aralık yarı açık [baslangic, bitis): iade günü sonraki kiralamanın
--     başlangıç günü olabilir.
--   * WHERE: iptal edilen kiralamalar kontrol dışıdır.
--   * UNIQUE yalnızca eşitliği, CHECK yalnızca tek satırı denetleyebildiği
--     için satırlar arası aralık çakışmasını ancak EXCLUDE yakalar.
-- =============================================================
ALTER TABLE kiralama ADD CONSTRAINT ex_kiralama_arac_tarih_cakismasi
    EXCLUDE USING gist (
        arac_id WITH =,
        daterange(baslangic, bitis, '[)') WITH &&
    )
    WHERE (durum <> 'iptal');
