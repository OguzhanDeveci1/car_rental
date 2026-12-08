-- =============================================================
-- Araç Kiralama Sistemi — Tablolar
-- Tabloların (CREATE TABLE) tanımları.
-- Veritabanı: PostgreSQL
-- =============================================================
--
-- Bu dosya yalnızca kolonları, veri tiplerini, NOT NULL ve DEFAULT
-- tanımlarını içerir. İsimli kısıtların tamamı (PK, FK, UNIQUE, CHECK,
-- EXCLUDE) 02_kisitlar.sql dosyasında ALTER TABLE ile eklenir.
-- Kolon tipleri ve NULL kararları için referans: docs/er_diyagrami.dbml
--
-- İster 1 : 9 tablo (en az 6 varlık)
-- İster 2 : 3NF şema (gerekçe: docs/normalizasyon.md)
-- İster 3 : Her tabloda vekil anahtar: <tablo>_id INTEGER GENERATED ALWAYS AS IDENTITY
-- İster 4 : NOT NULL ve DEFAULT kısıtları (aşağıda kolon tanımlarında)
--
-- Kodlama kuralları:
--   * Para alanları NUMERIC(10,2), tarihler DATE, zaman damgaları TIMESTAMPTZ.
--   * Durum/tip alanları VARCHAR'dır; izinli değerler 02'de CHECK ile sınırlanır.
-- =============================================================


-- -------------------------------------------------------------
-- sube: Kiralama şubeleri
-- -------------------------------------------------------------
CREATE TABLE sube (
    sube_id  INTEGER      GENERATED ALWAYS AS IDENTITY,
    ad       VARCHAR(100) NOT NULL,
    il       VARCHAR(50)  NOT NULL,
    adres    VARCHAR(255) NOT NULL,
    telefon  VARCHAR(20)  NOT NULL
);
COMMENT ON TABLE sube IS 'Kiralama şubeleri';


-- -------------------------------------------------------------
-- personel: Şube çalışanları
-- db_kullanici: Personelin PostgreSQL kullanıcı adı. RLS ve procedure'ler
-- current_user ile bu kolonu eşleştirerek personelin şubesini bulur
-- (Kural 7). Veritabanı hesabı olmayan personel için NULL.
-- -------------------------------------------------------------
CREATE TABLE personel (
    personel_id      INTEGER     GENERATED ALWAYS AS IDENTITY,
    sube_id          INTEGER     NOT NULL,
    ad               VARCHAR(50) NOT NULL,
    soyad            VARCHAR(50) NOT NULL,
    rol              VARCHAR(20) NOT NULL,
    db_kullanici     VARCHAR(63),
    ise_giris_tarihi DATE        NOT NULL
);
COMMENT ON TABLE personel IS 'Şube çalışanları';
COMMENT ON COLUMN personel.db_kullanici IS 'PostgreSQL kullanıcı adı; current_user ile eşleştirilir (Kural 7)';


-- -------------------------------------------------------------
-- marka: Araç markaları
-- -------------------------------------------------------------
CREATE TABLE marka (
    marka_id INTEGER     GENERATED ALWAYS AS IDENTITY,
    ad       VARCHAR(50) NOT NULL
);
COMMENT ON TABLE marka IS 'Araç markaları';


-- -------------------------------------------------------------
-- model: Marka modelleri ve teknik özellikleri
-- 3NF: yakıt, vites ve segment modele aittir; araçta tekrarlanmaz.
-- -------------------------------------------------------------
CREATE TABLE model (
    model_id   INTEGER     GENERATED ALWAYS AS IDENTITY,
    marka_id   INTEGER     NOT NULL,
    ad         VARCHAR(50) NOT NULL,
    yakit_tipi VARCHAR(10) NOT NULL,
    vites      VARCHAR(10) NOT NULL,
    segment    VARCHAR(10) NOT NULL
);
COMMENT ON TABLE model IS 'Marka modelleri; teknik özellikler burada tutulur';


-- -------------------------------------------------------------
-- arac: Filodaki araçlar
-- gunluk_ucret: güncel liste fiyatı (geçmiş kiralamalar kendi kopyasını tutar).
-- durum: Araç silinmez, filodan çıkınca 'pasif' yapılır.
-- -------------------------------------------------------------
CREATE TABLE arac (
    arac_id      INTEGER       GENERATED ALWAYS AS IDENTITY,
    model_id     INTEGER       NOT NULL,
    sube_id      INTEGER       NOT NULL,
    plaka        VARCHAR(15)   NOT NULL,
    model_yili   SMALLINT      NOT NULL,
    renk         VARCHAR(30)   NOT NULL,
    km           INTEGER       NOT NULL DEFAULT 0,
    gunluk_ucret NUMERIC(10,2) NOT NULL,
    durum        VARCHAR(10)   NOT NULL DEFAULT 'musait'
);
COMMENT ON TABLE arac IS 'Filodaki araçlar';
COMMENT ON COLUMN arac.gunluk_ucret IS 'Güncel liste fiyatı';


-- -------------------------------------------------------------
-- musteri: Müşteriler
-- email isteğe bağlıdır (NULL olabilir) ama doluysa tekildir.
-- -------------------------------------------------------------
CREATE TABLE musteri (
    musteri_id     INTEGER      GENERATED ALWAYS AS IDENTITY,
    tc_no          CHAR(11)     NOT NULL,
    ad             VARCHAR(50)  NOT NULL,
    soyad          VARCHAR(50)  NOT NULL,
    dogum_tarihi   DATE         NOT NULL,
    telefon        VARCHAR(20)  NOT NULL,
    email          VARCHAR(150),
    ehliyet_no     VARCHAR(20)  NOT NULL,
    ehliyet_tarihi DATE         NOT NULL,
    kayit_tarihi   DATE         NOT NULL DEFAULT current_date
);
COMMENT ON TABLE musteri IS 'Müşteriler';


-- -------------------------------------------------------------
-- kiralama: Kiralama sözleşmeleri
-- bitis        : planlanan iade günü; süre = bitis - baslangic (Kural 4)
-- iade_tarihi  : araç iade edilene kadar NULL
-- baslangic_km : teslim anındaki araç km'si (anlık değer)
-- gunluk_ucret : kiralama anındaki fiyatın kopyası (Kural 10, tarihsel fiyat)
-- toplam_ucret : indirim uygulanmış sözleşme tutarı (Kural 5)
-- ceza_tutari  : geç iade cezası (Kural 6)
-- iptal_nedeni : yalnızca iptal edilen kiralamada dolu (sp_kiralama_iptal yazar)
-- -------------------------------------------------------------
CREATE TABLE kiralama (
    kiralama_id      INTEGER       GENERATED ALWAYS AS IDENTITY,
    arac_id          INTEGER       NOT NULL,
    musteri_id       INTEGER       NOT NULL,
    personel_id      INTEGER       NOT NULL,
    baslangic        DATE          NOT NULL,
    bitis            DATE          NOT NULL,
    iade_tarihi      DATE,
    baslangic_km     INTEGER       NOT NULL,
    iade_km          INTEGER,
    gunluk_ucret     NUMERIC(10,2) NOT NULL,
    toplam_ucret     NUMERIC(10,2) NOT NULL,
    ceza_tutari      NUMERIC(10,2) NOT NULL DEFAULT 0,
    durum            VARCHAR(12)   NOT NULL DEFAULT 'aktif',
    iptal_nedeni     VARCHAR(255),
    olusturma_zamani TIMESTAMPTZ   NOT NULL DEFAULT now()
);
COMMENT ON TABLE kiralama IS 'Kiralama sözleşmeleri';
COMMENT ON COLUMN kiralama.gunluk_ucret IS 'Kiralama anındaki fiyatın kopyası (tarihsel fiyat, Kural 10)';
COMMENT ON COLUMN kiralama.toplam_ucret IS 'İndirim uygulanmış sözleşme tutarı (Kural 5)';


-- -------------------------------------------------------------
-- odeme: Kiralama ödemeleri (bir kiralamanın birden fazla ödemesi olabilir)
-- kart_son4: yalnızca kredi kartı ödemelerinde dolu (maskeleme için yalnızca son 4 hane)
-- -------------------------------------------------------------
CREATE TABLE odeme (
    odeme_id     INTEGER       GENERATED ALWAYS AS IDENTITY,
    kiralama_id  INTEGER       NOT NULL,
    tutar        NUMERIC(10,2) NOT NULL,
    odeme_zamani TIMESTAMPTZ   NOT NULL DEFAULT now(),
    yontem       VARCHAR(12)   NOT NULL,
    kart_son4    CHAR(4)
);
COMMENT ON TABLE odeme IS 'Kiralama ödemeleri; parçalı ödeme desteklenir';


-- -------------------------------------------------------------
-- bakim: Araç bakım kayıtları (Kural 9: her 10.000 km'de bir bakım)
-- -------------------------------------------------------------
CREATE TABLE bakim (
    bakim_id     INTEGER       GENERATED ALWAYS AS IDENTITY,
    arac_id      INTEGER       NOT NULL,
    bakim_tarihi DATE          NOT NULL,
    bakim_km     INTEGER       NOT NULL,
    aciklama     TEXT,
    maliyet      NUMERIC(10,2) NOT NULL
);
COMMENT ON TABLE bakim IS 'Araç bakım kayıtları';
