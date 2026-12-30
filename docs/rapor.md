# Araç Kiralama Sistemi — Veritabanı Dersi Proje Raporu

PostgreSQL 17 · Next.js 16 · 2026-12-08

Bu rapor `docs/` altındaki ayrıntılı belgelerin özetidir. Her bölümün sonunda ayrıntılı belgeye ve SQL dosyasına bağlantı vardır. Kodun tamamı raporda yer almaz; önemli parçalar kısaltılmış ve açıklanmış olarak verilmiştir. Bütün sayılar sıfırdan kurulmuş veritabanından, katalog sorgulanarak alınmıştır (`tests/kontrol_listesi.sql`, `docs/kontrol_listesi.md`).

## İçindekiler

1. [Giriş](#1-giriş)
2. [İş kuralları](#2-iş-kuralları)
3. [Veritabanı tasarımı: ER diyagramı ve normalizasyon](#3-veritabanı-tasarımı-er-diyagramı-ve-normalizasyon)
4. [Anahtar ve veri bütünlüğü stratejisi, kısıtlar](#4-anahtar-ve-veri-bütünlüğü-stratejisi-kısıtlar)
5. [Sorgu performansı stratejileri](#5-sorgu-performansı-stratejileri)
6. [View'lar](#6-viewlar)
7. [Stored procedure'ler](#7-stored-procedureler)
8. [Kullanıcı tanımlı fonksiyonlar](#8-kullanıcı-tanımlı-fonksiyonlar)
9. [Yetkilendirme ve maskeleme](#9-yetkilendirme-ve-maskeleme)
10. [Ön yüz](#10-ön-yüz)
11. [Sonuç ve olası geliştirmeler](#11-sonuç-ve-olası-geliştirmeler)

---

## 1. Giriş

**Konu.** Birden çok şubesi olan bir araç kiralama işletmesi: şubeler, personel, marka/model kataloğu, araç filosu, müşteriler, kiralamalar, ödemeler ve bakımlar.

**Amaç.** İş kurallarını uygulama koduna bırakmadan **veritabanının kendisinde** korumak. Tarih çakışması bir kısıtla, ücret ve ceza hesabı fonksiyonlarla, kiralama ve iade akışı procedure'lerle, "personel yalnızca kendi şubesini görür" kuralı satır düzeyi güvenlikle (RLS), müşteri kişisel verisinin gizliliği maskeli view'larla sağlanır. Ön yüz yalnızca bu nesneleri çağırır. Ön yüzde bir hata olsa bile veritabanı yanlış bir işleme izin vermez.

**Ortam.**

| Bileşen | Seçim |
|---|---|
| Veritabanı | PostgreSQL 17, Docker (`docker-compose.yml`), saat dilimi `Europe/Istanbul` |
| Kurulum | `kur.ps1` / `kur.sh`: şemayı silip `sql/01…08` dosyalarını sırayla, ilk hatada durarak çalıştırır |
| Test verisi | Belirlenimli üretim (`setseed`): 10.000 müşteri, 200 araç, 6 şube, ~50.500 kiralama, ~67.000 ödeme; son 3 yıl |
| Ön yüz | Next.js 16 (App Router), `pg` sürücüsü, ORM yok |

**Dosya düzeni.**

| Dosya | İçerik |
|---|---|
| `sql/01_tablolar.sql` | 9 tablo |
| `sql/02_kisitlar.sql` | PK, FK, UNIQUE, CHECK, EXCLUDE |
| `sql/03_test_verisi.sql` | Örnek veri |
| `sql/04_fonksiyonlar.sql` | 8 fonksiyon |
| `sql/05_viewlar.sql` | 8 view + 1 materialized view |
| `sql/06_procedurelar.sql` | 4 procedure |
| `sql/07_indexler.sql` | 10 index |
| `sql/08_roller_yetkiler.sql` | Roller, GRANT/REVOKE, RLS, RLS yardımcı fonksiyonu |
| `tests/` | Doğrulama ve test betikleri |
| `perf/` | Index önce/sonra ölçümü |
| `app/` | Ön yüz |

---

## 2. İş kuralları

On iş kuralının her biri en az bir veritabanı nesnesiyle korunur. Bir kural birden çok katmanda korunuyorsa, ilk katman kullanıcıya anlaşılır bir hata mesajı verir, son katman (kısıt) ise atlanamaz.

| # | Kural | Koruyan nesne | Tür |
|---|---|---|---|
| 1 | Bir araç aynı tarih aralığında yalnızca bir aktif/tamamlanmış kiralamaya sahip olabilir (iptaller hariç) | `ex_kiralama_arac_tarih_cakismasi`; önceden kontrol `fn_arac_musait_mi` | EXCLUDE + fonksiyon |
| 2 | Müşteri en az 21 yaşında, ehliyeti en az 2 yıllık | `sp_kiralama_olustur` (başlangıç gününe göre) | Procedure |
| 3 | `bakimda` / `pasif` araç kiralanamaz | `fn_arac_musait_mi`, `sp_kiralama_olustur` | Fonksiyon + procedure |
| 4 | Süre 1–90 gün | `chk_kiralama_sure` | CHECK |
| 5 | 7+ gün %10, 30+ gün %20 indirim | `fn_indirim_orani`, `fn_kiralama_ucreti` | Fonksiyon |
| 6 | Geç iade: geciken gün × günlük ücret × %150 | `fn_gecikme_cezasi`, `sp_arac_iade` | Fonksiyon + procedure |
| 7 | Personel yalnızca kendi şubesinin araçlarını kiralar ve kiralamalarını görür | Procedure'ler (`fn_oturum_personeli`) + RLS (`pol_arac_sube_personeli`, `pol_kiralama_sube_personeli`) | Procedure + RLS |
| 8 | İade km'si başlangıç km'sinden küçük olamaz | `chk_kiralama_iade_km`, `sp_arac_iade` | CHECK + procedure |
| 9 | Her 10.000 km'de bakım | `v_bakimi_yaklasan_araclar`, `sp_arac_iade` (eşik dolunca araç `bakimda`) | View + procedure |
| 10 | Kiralama anındaki günlük ücret kiralamaya kopyalanır | `kiralama.gunluk_ucret`, `sp_kiralama_olustur` | Tasarım kararı |

**Kural 2 neden CHECK değil?** CHECK ifadeleri zamandan bağımsız (immutable) olmalıdır; `current_date` kullanan bir CHECK, dün geçerli olan satırı bugün geçersiz sayabilir ve PostgreSQL bunu yeniden denetlemez. Yaş ve ehliyet süresi kiralama başlangıç gününe göre procedure içinde kontrol edilir. Zamandan bağımsız olan kısım ise CHECK'tir: `chk_musteri_ehliyet_yasi` (ehliyet, doğumdan en az 18 yıl sonra alınmış olmalı).

**Kural 10 bir normalizasyon ihlali değildir.** `kiralama.gunluk_ucret` aracın güncel fiyatının kopyası değil, sözleşmedeki **tarihsel fiyattır**. Aracın fiyatı sonradan artsa bile geçmiş kiralamaların tutarı değişmez (bkz. bölüm 3.3).

Ayrıntı: [`is_kurallari.md`](is_kurallari.md)

---

## 3. Veritabanı tasarımı: ER diyagramı ve normalizasyon

### 3.1 ER diyagramı

9 varlık, 9 ilişki; hepsi 1-N. Müşteri ↔ araç arasındaki çoka çok ilişki `kiralama` ile çözülür. `kiralama` yalnızca bir bağlantı tablosu değildir; tarih, km, ücret ve durum gibi kendi nitelikleri olan bağımsız bir varlıktır.

```mermaid
erDiagram
    sube ||--o{ personel : "çalıştırır"
    sube ||--o{ arac : "barındırır"
    marka ||--o{ model : "üretir"
    model ||--o{ arac : "örneğidir"
    arac ||--o{ kiralama : "kiralanır"
    musteri ||--o{ kiralama : "yapar"
    personel ||--o{ kiralama : "işlemi yapar"
    kiralama ||--o{ odeme : "ödenir"
    arac ||--o{ bakim : "bakım görür"

    sube {
        integer sube_id PK
        varchar ad UK
    }
    personel {
        integer personel_id PK
        integer sube_id FK
        varchar rol
        varchar db_kullanici UK
    }
    marka {
        integer marka_id PK
        varchar ad UK
    }
    model {
        integer model_id PK
        integer marka_id FK
        varchar ad
        varchar segment
    }
    arac {
        integer arac_id PK
        integer model_id FK
        integer sube_id FK
        varchar plaka UK
        integer km
        numeric gunluk_ucret
        varchar durum
    }
    musteri {
        integer musteri_id PK
        char tc_no UK
        varchar ehliyet_no UK
        date dogum_tarihi
        date ehliyet_tarihi
    }
    kiralama {
        integer kiralama_id PK
        integer arac_id FK
        integer musteri_id FK
        integer personel_id FK
        date baslangic
        date bitis
        date iade_tarihi
        numeric gunluk_ucret
        numeric toplam_ucret
        numeric ceza_tutari
        varchar durum
    }
    odeme {
        integer odeme_id PK
        integer kiralama_id FK
        numeric tutar
        varchar yontem
    }
    bakim {
        integer bakim_id PK
        integer arac_id FK
        integer bakim_km
        numeric maliyet
    }
```

Tam şema (bütün kolonlar, tipler, NULL kuralları): [`er_diyagrami.md`](er_diyagrami.md), [`er_diyagrami.dbml`](er_diyagrami.dbml) (dbdiagram.io).

### 3.2 Normalizasyon

Tasarım, tek bir "kiralama formu"ndan (normalize edilmemiş yapı) başlanarak adım adım çıkarıldı:

| Adım | Ne yapıldı | Giderilen sorun |
|---|---|---|
| UNF → 1NF | Tekrarlayan ödeme grupları ayrı satırlara alındı; her alan atomik | Bir hücrede birden çok ödeme |
| 1NF → 2NF | Bileşik anahtarın yalnızca bir parçasına bağlı alanlar (ödeme bilgisi ↔ kiralama bilgisi) ayrıldı | Kısmi bağımlılık |
| 2NF → 3NF | Geçişli bağımlılıklar ayrıldı: plaka → model → marka; personel → şube → adres; tc_no → müşteri bilgileri | Güncelleme, ekleme, silme anomalileri |
| Fiziksel tasarım | Her tabloya değişmeyen vekil anahtar (`<tablo>_id IDENTITY`); doğal anahtarlar UNIQUE olarak korundu | Plaka/TC değişince FK'lerin bozulması |

Sonuçta her tablonun bütün belirleyicileri aday anahtardır; tablolar 3NF'nin yanında **BCNF**'yi de sağlar. Örneğin `arac` tablosunda marka tutulmaz: `arac → model → marka` yolu geçişli bağımlılık olurdu.

### 3.3 Bilinçli sapma: kiralama anındaki değerler

| Alan | Neden saklanıyor | Değerlendirme |
|---|---|---|
| `kiralama.gunluk_ucret` | Sözleşmedeki tarihsel fiyat (Kural 10) | **İhlal değil.** `arac_id → gunluk_ucret` geçerli değil: aynı araç farklı kiralamalarda farklı fiyatla kiralanır |
| `kiralama.baslangic_km` | `arac.km` her iadede değişir; teslim anındaki km başka yerden bulunamaz | İhlal değil |
| `kiralama.toplam_ucret`, `ceza_tutari` | Sözleşme ve iade anındaki tutar; indirim/ceza oranları ileride değişebilir | **Kontrollü türetilmiş alan** |
| `arac.durum = 'kirada'` | Hızlı sorgu | Kontrollü türetilmiş alan (`bakimda`/`pasif` türetilemez) |

Türetilmiş alanlar elle bozulamaz: bunlara yalnızca procedure'ler yazar, hesabı fonksiyonlar yapar ve hiçbir uygulama rolünün tablolara yazma yetkisi yoktur.

Ayrıntı: [`normalizasyon.md`](normalizasyon.md)

---

## 4. Anahtar ve veri bütünlüğü stratejisi, kısıtlar

### 4.1 Strateji

- **Vekil birincil anahtar:** `<tablo>_id INTEGER GENERATED ALWAYS AS IDENTITY`. `ALWAYS`, değerin elle verilmesini engeller.
- **Doğal anahtarlar UNIQUE:** plaka, TC no, ehliyet no, e-posta, marka adı, şube adı, (marka, model adı), personelin veritabanı kullanıcı adı.
- **Bütün FK'ler isimli ve `ON DELETE RESTRICT`:** Kiralama, ödeme ve bakım finansal/tarihsel kayıtlardır; zincirleme silinmemelidir. Kayıtlar fiziksel olarak silinmez: araç `pasif`, kiralama `iptal` yapılır. PK'ler değişmediği için `ON UPDATE` varsayılan (`NO ACTION`) bırakıldı.
- **Bütün kısıtlar isimli ve önekli** (`pk_ fk_ uq_ chk_ ex_`): hata mesajında hangi kuralın çiğnendiği okunur, ön yüz de buna göre mesaj seçer.

### 4.2 Kısıtların dağılımı (katalogdan)

| Tür | Adet |
|---|---:|
| CHECK | 26 |
| PRIMARY KEY | 9 |
| FOREIGN KEY | 9 |
| UNIQUE | 8 |
| EXCLUDE | 1 |
| **Toplam** | **53** (5 tür) |

Bunlara ek olarak 59 NOT NULL kolon ve 7 DEFAULT vardır.

### 4.3 Önemli örnekler

**EXCLUDE: aynı araç için tarih çakışması yasağı (Kural 1)** — `sql/02_kisitlar.sql`

```sql
ALTER TABLE kiralama ADD CONSTRAINT ex_kiralama_arac_tarih_cakismasi
    EXCLUDE USING gist (
        arac_id WITH =,
        daterange(baslangic, bitis, '[)') WITH &&
    )
    WHERE (durum <> 'iptal');
```

- "Aynı `arac_id`'ye sahip ve tarih aralıkları kesişen (`&&`) iki satır bulunamaz" anlamına gelir.
- `'[)'`: bitiş günü dahil değil; bir kiralamanın bittiği gün aynı araç yeniden kiralanabilir.
- `WHERE (durum <> 'iptal')`: iptal edilen kiralamalar kurala katılmaz.
- UNIQUE veya CHECK bunu yapamaz: CHECK tek satıra bakar, UNIQUE yalnızca eşitliği karşılaştırır. Aralık kesişimini yalnızca EXCLUDE ifade eder.
- Eşzamanlı iki işlem aynı aracı aynı tarihlere yazmaya çalışırsa biri kesinlikle reddedilir (uygulama katmanındaki "önce kontrol et, sonra yaz" yöntemi bunu garanti edemez).
- `arac_id WITH =` kısmı için `btree_gist` eklentisi gerekir.

**CHECK örnekleri** — `sql/02_kisitlar.sql`

```sql
-- Kural 4: süre 1–90 gün
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_sure
    CHECK (bitis - baslangic BETWEEN 1 AND 90);

-- İptal nedeni yalnızca iptal edilmiş kiralamada olabilir
ALTER TABLE kiralama ADD CONSTRAINT chk_kiralama_iptal_nedeni
    CHECK (iptal_nedeni IS NULL OR durum = 'iptal');

-- Zamandan bağımsız yaş kuralı (Kural 2'nin CHECK ile korunabilen kısmı)
ALTER TABLE musteri ADD CONSTRAINT chk_musteri_ehliyet_yasi
    CHECK (ehliyet_tarihi >= dogum_tarihi + INTERVAL '18 years');
```

Diğer CHECK'ler: izinli değer kümeleri (`durum`, `rol`, `yakit_tipi`, `vites`, `segment`, `yontem`), pozitif tutarlar, tarih sırası, iade km'si, TC no, e-posta ve kart son 4 hanesinin biçimi, tamamlanmış kiralamada iade bilgilerinin dolu olması.

Ayrıntı: [`er_diyagrami.md`](er_diyagrami.md) (strateji), [`is_kurallari.md`](is_kurallari.md) (kısıt listesi), `sql/02_kisitlar.sql`

---

## 5. Sorgu performansı stratejileri

### 5.1 Yöntem

`perf/olcum.sh`, 07'nin index'lerini siler ve 6 kritik sorguyu `EXPLAIN (ANALYZE, BUFFERS)` ile 5'er kez çalıştırır; sonra index'leri kurup aynı ölçümü tekrarlar. 5 çalıştırmanın ortancası alınır. Her aşamadan önce `VACUUM ANALYZE` çalışır. Planlar `perf/sonuclar/once/` ve `perf/sonuclar/sonra/` altında saklanır.

### 5.2 Önce / sonra

| Sorgu | Önce (ms) | Sonra (ms) | Hızlanma | Buffer önce → sonra | Plan değişimi |
|---|---:|---:|---:|---:|---|
| (a) Şube + tarih + segment için müsait araç | 0,186 | 0,190 | 1,0× | 21 → 21 | Yok; çakışma kontrolü zaten EXCLUDE'un GiST index'ini kullanıyor |
| (b) TC no ile müşterinin kiralama geçmişi | 90,499 | 0,322 | **281×** | 13.924 → 188 | `kiralama` ve `odeme` Seq Scan → FK index'leri |
| (c) Plakaya göre aracın kiralamaları | 7,564 | 0,472 | **16×** | 676 → 310 | Seq Scan + Hash Join → composite index |
| (d) Geciken iadeler | 42,937 | 36,234 | 1,2× | 890 → 236 | `kiralama` erişimi partial index ile 5,8 → 0,02 ms; süre maskelemede geçiyor |
| (e1) Aylık gelir — normal view | 93,711 | 94,394 | 1,0× | 1.107 → 1.107 | Yok (tüm tablo toplanıyor) |
| (e2) Aylık gelir — materialized view | 0,093 | 0,086 | — | 3 → 3 | e1'e göre **~1.000×** |
| (f) Son 30 günün ödemeleri | 11,111 | 0,853 | **13×** | 574 → 751 | Seq Scan → Index Scan |

### 5.3 Kullanılan index türleri — `sql/07_indexler.sql`

```sql
-- B-tree, FK kolonu: PostgreSQL FK'nin çocuk tarafına index açmaz
CREATE INDEX ix_kiralama_musteri_id ON kiralama (musteri_id);

-- Composite: aracın kiralamaları, en yeniden eskiye
CREATE INDEX ix_kiralama_arac_baslangic ON kiralama (arac_id, baslangic DESC);

-- Partial: 50.000 kiralamanın yalnızca ~120 aktif olanı index'e girer (16 kB)
CREATE INDEX ix_kiralama_bitis_aktif ON kiralama (bitis) WHERE durum = 'aktif';
```

| Tür | Nesne | Etkisi |
|---|---|---|
| B-tree (FK) | 6 index: `ix_kiralama_musteri_id`, `ix_odeme_kiralama_id`, … | (b) 281×; FK silme kontrolleri tablo taramasından kurtuldu |
| B-tree (aralık) | `ix_odeme_odeme_zamani` | (f) 13× |
| Composite | `ix_kiralama_arac_baslangic` | (c) 16×; "son 10 kiralama" sorgusunda Sort adımı olmadan Index Scan |
| Partial | `ix_kiralama_bitis_aktif`, `ix_arac_sube_model_musait` | Küçük index; koşulu sağlamayan satırlar için yazma maliyeti yok |
| GiST | `ex_kiralama_arac_tarih_cakismasi` (kısıtla gelir) | Kural 1'i korurken çakışma aramalarına da hizmet ediyor |
| Materialized view | `mv_sube_aylik_gelir` + `uq_mv_sube_aylik_gelir` | Rapor 93,7 → 0,09 ms; `REFRESH … CONCURRENTLY` |

**En çarpıcı plan farkı (b):** Index'ler olmadan, müşterinin 23 kiralamasının her biri için `odeme` tablosunun 66.893 satırı baştan sona tarandı (`loops=23`, ~1,5 milyon satır). FK index'leriyle yalnızca ilgili 23 + 23 satır okunuyor.

### 5.4 Dürüst değerlendirme

- **(a)'da fark yok:** `arac` tablosu 200 satır, yani 2 sayfa. Tamamını okumak index'e gitmekten ucuz; planlayıcı doğru seçimi yapıyor.
- **(d)'de toplam süre az düştü:** Partial index kendi işini yapıyor (5,8 → 0,02 ms). Kalan ~35 ms, view'ın müşteri adını `security_barrier` olan `v_musteri_maskeli` üzerinden almasından geliyor: 21 satır için 10.000 müşterinin tamamı maskeleniyor. Güvenlik tercih edildi; hiçbir role `musteri` tablosunda yetki verilmedi.
- **Yazma maliyeti:** 20.000 satırlık toplu eklemede index'ler %25–100 ek maliyet getirdi (sayfa erişimi 2–2,5 katı). Sistem okuma ağırlıklı olduğu için kabul edildi.
- **MV yenileme:** `CONCURRENTLY` ile yenileme sırasında okumalar engellenmez (MV'de UNIQUE index gerekir). Önerilen strateji: her gece yenileme, ay kapanışında elle. Ön yüzdeki "Raporu yenile" düğmesi yalnızca yöneticide çalışır.

Ayrıntı: [`performans.md`](performans.md), `perf/sonuclar/ozet.md`

---

## 6. View'lar

8 view ve 1 materialized view (`sql/05_viewlar.sql`).

| View | Amacı | Kullanan rol | Güvenlik |
|---|---|---|---|
| `v_musait_araclar` | Bugün kiralanabilir araçlar, model/marka/şube bilgisiyle | Yönetici, şube personeli | `security_invoker` (RLS) |
| `v_aktif_kiralamalar` | Aktif kiralamalar, kalan gün, gecikme bayrağı | Yönetici, şube personeli | `security_invoker` (RLS) |
| `v_geciken_iadeler` | Gecikmiş iadeler ve bugüne göre tahmini ceza | Yönetici, şube personeli | `security_invoker` (RLS) |
| `v_bakimi_yaklasan_araclar` | Son bakımdan bu yana km, bakıma kalan km (Kural 9) | Yönetici, şube personeli | `security_invoker` (RLS) |
| `v_musteri_maskeli` | Müşteri, kişisel veriler maskeli | Yönetici, şube personeli | `security_barrier` |
| `v_musteri_kiralama_gecmisi` | Müşteri başına kiralama sayısı, harcama, sık segment | Yönetici | `security_barrier` |
| `v_odeme_ozeti` | Kiralama başına beklenen, ödenen, kalan bakiye | Yönetici, muhasebe | — |
| `v_sube_aylik_gelir` | Şube × ay gelir raporu (güncel) | Yönetici, muhasebe | — |
| `mv_sube_aylik_gelir` | Aynı rapor, önceden hesaplanmış | Yönetici, muhasebe | Materialized view |

**Maskeli view** — `sql/05_viewlar.sql`

```sql
CREATE VIEW v_musteri_maskeli
WITH (security_barrier = true)
AS
SELECT m.musteri_id, m.ad, m.soyad,
       fn_maskele_tc(m.tc_no)        AS tc_no_maskeli,    -- 394******22
       fn_maskele_telefon(m.telefon) AS telefon_maskeli,  -- 0535 *** 57 45
       fn_maskele_email(m.email)     AS email_maskeli,    -- f***1@example.com
       '***'::text                   AS ehliyet_no,
       extract(year FROM age(current_date, m.dogum_tarihi))::int AS yas,
       (m.dogum_tarihi + INTERVAL '21 years' <= current_date
        AND m.ehliyet_tarihi + INTERVAL '2 years' <= current_date) AS kiralayabilir,
       m.kayit_tarihi
FROM musteri m;
```

- Ham doğum tarihi yerine yalnızca yaş, ham ehliyet tarihi yerine `kiralayabilir` bayrağı verilir: personel işini yapabilir ama kişisel veriyi göremez.
- `security_barrier`: kullanıcının yazdığı bir WHERE koşulunun (örneğin sızdıran bir fonksiyon) maskelemeden önce ham satırlara uygulanmasını engeller.

**`security_invoker` ve `security_barrier` kararı.** Normal bir view sahibinin yetkisiyle çalışır ve sahip süper kullanıcı olduğu için RLS'i atlar. Şube bazlı view'lar bu yüzden `security_invoker = true` yapıldı (08): sorgulayan kullanıcının yetkisi ve RLS politikaları uygulanır, `personel_ist` yalnızca İstanbul satırlarını görür. Maskeli view'lar ise bilerek sahibinin yetkisiyle çalışır: kullanıcının `musteri` tablosunda yetkisi yoktur, view bir "kapı" görevi görür.

**Normal view ve MV aynı tanımı paylaşır:** `mv_sube_aylik_gelir`, `v_sube_aylik_gelir`'den seçer; testler iki sonucun satır satır aynı olduğunu doğrular (`tests/view_testleri.sql`).

Ayrıntı: [`viewlar.md`](viewlar.md)

---

## 7. Stored procedure'ler

4 procedure (`sql/06_procedurelar.sql`). Hepsi `SECURITY DEFINER` ve `SET search_path = public, pg_temp`.

| Procedure | Ne yapar | Kurallar |
|---|---|---|
| `sp_kiralama_olustur(p_arac_id, p_musteri_id, p_personel_id, p_baslangic, p_bitis, INOUT p_kiralama_id)` | Kontroller → ücreti hesapla → kiralamayı yaz → bugün başlıyorsa araç `kirada` | 1, 2, 3, 5, 7, 10 |
| `sp_arac_iade(p_kiralama_id, p_iade_km, p_odeme_yontemi, p_kart_son4)` | Ceza hesapla → kiralamayı kapat → ödemeyi yaz → araç km'sini güncelle → 10.000 km dolduysa araç `bakimda` | 6, 7, 8, 9 |
| `sp_kiralama_iptal(p_kiralama_id, p_neden)` | Yalnızca başlamamış aktif kiralama; durum `iptal`, araç gerekirse `musait` | 1, 7 |
| `sp_musteri_ekle(p_tc_no, p_ad, p_soyad, p_dogum_tarihi, p_telefon, p_ehliyet_no, p_ehliyet_tarihi, p_email, INOUT p_musteri_id)` | Biçim ve tarih kontrolü → müşteriyi yaz; tekrar eden TC, e-posta ve ehliyet no UNIQUE ile reddedilir. Personel, `musteri` tablosunda yetkisi olmadan kayıt ekler | — (2 için bilgi verir) |

**`sp_kiralama_olustur` akışından parçalar**

```sql
-- Kimlik: işlemi yapan personel (SET ROLE ile seçilen rol, yoksa oturum kullanıcısı)
v_oturum := fn_oturum_personeli();
IF v_oturum.rol = 'personel' AND v_oturum.personel_id <> p_personel_id THEN
    RAISE EXCEPTION 'Başka bir personel adına kiralama oluşturamazsınız.'
        USING ERRCODE = 'insufficient_privilege';
END IF;

-- Kural 2: başlangıç gününe göre yaş
IF v_musteri.dogum_tarihi + INTERVAL '21 years' > p_baslangic THEN
    RAISE EXCEPTION 'Müşteri en az 21 yaşında olmalıdır ...'
        USING ERRCODE = 'check_violation';
END IF;

-- Aynı araç üzerindeki eşzamanlı işlemleri sıraya sok
SELECT * INTO v_arac FROM arac WHERE arac_id = p_arac_id FOR UPDATE;

-- Kural 1 ve 3: önce anlaşılır mesajla kontrol
IF NOT fn_arac_musait_mi(p_arac_id, p_baslangic, p_bitis) THEN
    RAISE EXCEPTION '% plakalı araç seçilen tarihlerde dolu: % – % arasında başka bir kiralaması var.' ...
        USING ERRCODE = 'exclusion_violation';
END IF;

-- Kural 5 ve 10: ücret fonksiyonla, günlük ücret araçtan kopyalanır
v_toplam := fn_kiralama_ucreti(p_arac_id, p_baslangic, p_bitis);
INSERT INTO kiralama (..., baslangic_km, gunluk_ucret, toplam_ucret)
VALUES (..., v_arac.km, v_arac.gunluk_ucret, v_toplam);
-- EXCLUDE kısıtı son savunma hattıdır (exclusion_violation yakalanır)
```

**Neden SECURITY DEFINER?**

- Kullanıcılar ve `app_kullanici` tablolara **hiç yazamaz**. Yazma yalnızca bu procedure'lerle, procedure'ün kontrollerinden geçerek olur. INVOKER olsaydı, procedure'ü çalıştırabilmek için kullanıcıya `kiralama` tablosunda INSERT yetkisi vermek gerekirdi; bu yetkiyle kullanıcı procedure'ü atlayıp doğrudan INSERT de yapabilirdi.
- Riskleri kapatıldı: `search_path` sabitlendi (sahte nesne enjeksiyonu engellendi), EXECUTE `PUBLIC`'ten alınıp yalnızca ilgili rollere verildi, dinamik SQL yok.
- DEFINER içinde `current_user` procedure'ün sahibidir. Bu yüzden işlemi yapan kişi `fn_oturum_personeli()` ile bulunur (bölüm 9.3).

**Hata kodları.** Her hata anlamlı bir SQLSTATE taşır; ön yüz mesajı buna göre seçer: `23P01` çakışma, `23514` kural, `42501` yetki, `P0002` bulunamadı, `55000` durum (örn. bakımdaki araç), `22023` geçersiz parametre.

**Testler:** `tests/procedure_testleri.sql`, her senaryo `BEGIN … ROLLBACK` içinde: **45/45 OK**. Kimliğe bağlı senaryolar `tests/yetki_testleri.sh` içinde.

Ayrıntı: [`procedureler.md`](procedureler.md)

---

## 8. Kullanıcı tanımlı fonksiyonlar

9 fonksiyon: 8'i `sql/04_fonksiyonlar.sql`'de, RLS yardımcısı `sql/08_roller_yetkiler.sql`'de.

| Fonksiyon | Döndürdüğü | Volatility | Kural |
|---|---|---|---|
| `fn_indirim_orani(p_gun)` | 0 / 0,10 / 0,20 | IMMUTABLE | 5 |
| `fn_kiralama_ucreti(p_arac_id, p_baslangic, p_bitis)` | İndirimli toplam | STABLE | 5 |
| `fn_arac_musait_mi(p_arac_id, p_baslangic, p_bitis)` | boolean | STABLE | 1, 3 |
| `fn_gecikme_cezasi(p_kiralama_id, p_iade_tarihi)` | Ceza tutarı | STABLE | 6 |
| `fn_oturum_personeli()` | İşlemi yapan personelin kaydı | STABLE | 7 |
| `fn_maskele_tc(p_tc)` | `123******01` | IMMUTABLE | Maskeleme |
| `fn_maskele_telefon(p_tel)` | `0532 *** 45 67` | IMMUTABLE | Maskeleme |
| `fn_maskele_email(p_email)` | `a***@ornek.com` | IMMUTABLE | Maskeleme |
| `fn_aktif_kullanici_sube_id()` | İşlemi yapan personelin şubesi | STABLE, **DEFINER** | 7 (RLS) |

**Örnek: indirim oranı** — `sql/04_fonksiyonlar.sql`

```sql
CREATE FUNCTION fn_indirim_orani(p_gun INTEGER)
RETURNS NUMERIC
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
AS $$
    SELECT CASE WHEN p_gun >= 30 THEN 0.20
                WHEN p_gun >= 7  THEN 0.10
                ELSE 0 END::numeric;
$$;
```

`IMMUTABLE`: aynı girdiye her zaman aynı sonuç; planlayıcı sabit girdili çağrıyı bir kez hesaplar. Kural değişirse tek yerden değişir; hem procedure hem ön yüzdeki fiyat önizlemesi bu fonksiyonu kullanır.

**Örnek: geç iade cezası (Kural 6)** — `sql/04_fonksiyonlar.sql`

```sql
RETURN round(GREATEST(p_iade_tarihi - v_kiralama.bitis, 0)
             * v_kiralama.gunluk_ucret * 1.5, 2);
```

Ceza, aracın bugünkü fiyatıyla değil, kiralamadaki **tarihsel** günlük ücretle hesaplanır (Kural 10 ile tutarlı). Erken veya zamanında iadede ceza 0'dır.

**Volatility seçimi.** Tabloları okuyan fonksiyonlar `STABLE` (tek bir sorgu içinde sonuç değişmez), yalnızca girdiye bakanlar `IMMUTABLE`. Yanlış seçim, index ifadelerinde ya da planlamada hatalı sonuç verebileceği için her fonksiyon için ayrı karar verildi.

**Testler:** `tests/fonksiyon_testleri.sql`: indirim sınırları (6, 7, 29, 30 gün), çakışma senaryoları, ceza, maskeleme biçimleri, NULL ve hata durumları. Hepsi OK.

---

## 9. Yetkilendirme ve maskeleme

### 9.1 Roller

| Rol | Yetki |
|---|---|
| `rol_yonetici` | Tüm tablolar ve nesneler; `musteri` tablosunu yalnızca bu rol görür; MV yenileme (PG17 `MAINTAIN`) |
| `rol_sube_personeli` | View'ları okur, procedure'leri çalıştırır; müşteriyi yalnızca maskeli görür; RLS ile yalnızca kendi şubesi |
| `rol_muhasebe` | `v_odeme_ozeti`, gelir view'ları ve `kiralama`'nın yalnızca finansal kolonları |
| `app_kullanici` | Ön yüzün bağlandığı rol. Hiçbir tabloya yazamaz, `musteri` ve `odeme`'ye erişemez. Demo kullanıcılara `SET ROLE` ile geçebilir |

Demo kullanıcılar: `yonetici1` (yönetici), `personel_ist` (İstanbul Kadıköy), `personel_ank` (Ankara Çankaya), `muhasebe1` (muhasebe). Diğer 25 personelin de hesabı vardır: şube yöneticileri `yonetici_<il>` (`rol_yonetici`, tüm şubeleri görür), şube personeli `personel_<il>`, `personel_<il>2`, … (`rol_sube_personeli`, yalnızca kendi şubesi). `<il>`: `ist`, `ank`, `izm`, `ant`, `bur`, `tra`. Roller 08'de `personel.db_kullanici` kolonundan oluşturulur.

**Varsayılan yetkiler kapatıldı:** `PUBLIC`'ten şema ve fonksiyon yetkileri `REVOKE` edildi; her rol yalnızca ihtiyacı olanı alır. Kolon bazlı yetki örneği: muhasebe `kiralama`'da yalnızca `kiralama_id, baslangic, bitis, durum, toplam_ucret, ceza_tutari` kolonlarını okur.

### 9.2 Ön yüzün bağlantı mimarisi: `app_kullanici` + `SET LOCAL ROLE`

Ön yüz veritabanına tek bir rolle (`app_kullanici`) bağlanır, ama hiçbir sorguyu bu rolün yetkisiyle çalıştırmaz. Her işlem bir transaction içinde oturumdaki demo kullanıcının rolüne geçer:

```mermaid
sequenceDiagram
    participant T as Tarayıcı
    participant S as Next.js sunucusu
    participant P as PostgreSQL
    T->>S: İstek (imzalı oturum çerezi)
    S->>S: Çerezin HMAC imzasını doğrula, kullanıcıyı beyaz listede ara
    S->>P: BEGIN
    S->>P: SET LOCAL ROLE "personel_ist"
    S->>P: SELECT ... FROM v_aktif_kiralamalar ($1, $2 parametreli)
    P->>P: GRANT kontrolü (personel_ist'in yetkileri)
    P->>P: RLS: sube_id = fn_aktif_kullanici_sube_id()
    P-->>S: Yalnızca İstanbul satırları
    S->>P: COMMIT (rol otomatik geri alınır)
    S-->>T: HTML
```

`sql/08_roller_yetkiler.sql`:

```sql
GRANT yonetici1, personel_ist, personel_ank, muhasebe1 TO app_kullanici
    WITH INHERIT FALSE, SET TRUE;
```

- `SET TRUE`: `app_kullanici`, `SET ROLE` ile bu kullanıcılara geçebilir.
- `INHERIT FALSE`: `app_kullanici` bu kullanıcıların yetkilerini **miras almaz**. Açık olsaydı uygulama rolü, rol değiştirmeden yöneticinin bütün yetkilerine sahip olurdu.
- `SET LOCAL`: rol yalnızca transaction sonuna kadar geçerlidir. Havuzdaki bağlantı bir sonraki isteğe başka bir rolle geçmez.

`app/lib/db.ts`:

```ts
await istemci.query("BEGIN");
await istemci.query("SET LOCAL statement_timeout = '15s'");
if (!demoKullaniciMi(rol)) throw new Error("Geçersiz kullanıcı.");   // sabit beyaz liste
await istemci.query(`SET LOCAL ROLE ${istemci.escapeIdentifier(rol)}`);
// ... sorgular yalnızca $1, $2 parametreleriyle ...
```

`SET` komutu parametre kabul etmez; rol adı bu yüzden yalnızca sabit bir beyaz listeden (29 personel hesabı) gelir ve yine de `escapeIdentifier` ile tırnaklanır. Diğer bütün değerler parametrelidir.

### 9.3 RLS ve kimlik düzeltmesi

`arac` ve `kiralama` tablolarında RLS açıktır (7 politika). Şube personelinin politikası:

```sql
CREATE POLICY pol_kiralama_sube_personeli ON kiralama
    FOR SELECT TO rol_sube_personeli
    USING (arac_id IN (SELECT a.arac_id FROM arac a
                       WHERE a.sube_id = fn_aktif_kullanici_sube_id()));
```

Yardımcı fonksiyon, işlemi yapan kişinin şubesini bulur:

```sql
CREATE OR REPLACE FUNCTION fn_aktif_kullanici_sube_id()
RETURNS INTEGER LANGUAGE sql STABLE
SECURITY DEFINER SET search_path = public, pg_temp
AS $$
    SELECT p.sube_id FROM personel p
    WHERE p.db_kullanici = COALESCE(NULLIF(current_setting('role'), 'none'),
                                    session_user::text);
$$;
```

**Karşılaşılan sorun.** Fonksiyon SECURITY DEFINER'dır (RLS'in içinden `personel` tablosunu okuyabilmesi için). DEFINER içinde `current_user` her zaman fonksiyonun sahibini döndürür, işlemi yapan kişiyi değil. İlk sürüm bu yüzden `session_user` kullanıyordu. Bu, kullanıcının kendi adıyla bağlandığı testlerde doğru çalıştı. Ön yüz ise `app_kullanici` ile bağlanıp `SET ROLE` yaptığı için `session_user` her zaman `app_kullanici` oldu: personel kaydı bulunamadı, şube personeli hiçbir satır göremedi. Procedure'lerdeki `fn_oturum_personeli()` (INVOKER, ama DEFINER procedure'lerin içinden çağrılır) aynı sorunu yaşadı.

**Düzeltme.** `SET ROLE` ile seçilen rol `current_setting('role')` ile okunur; `SET ROLE` yapılmamışsa (`'none'`) `session_user` kullanılır. İki fonksiyon da bu kuralı kullanır.

**Kullanıcı adı neden parametre olarak alınmadı?** `fn_aktif_kullanici_sube_id(p_kullanici)` gibi bir tasarım güvenli olmazdı: RLS politikası parametreyi bir yerden almak zorundadır ve sorguyu çalıştıran herkes fonksiyonu başka bir kullanıcının adıyla çağırıp onun şubesini öğrenebilir, procedure'ler de başka biri adına işlem yapabilirdi. `current_setting('role')` ise ancak gerçekten üyesi olunan bir role `SET ROLE` yapılarak değişir; bunu veritabanı denetler, taklit edilemez.

**Kanıt:** `tests/yetki_testleri.sh`: **60/60 OK**. Her demo kullanıcı hem kendi adıyla hem ön yüz yolundan (`app_kullanici` + `SET ROLE`) test edildi (örn. "`personel_ist` Ankara kiralamasını iade edemez" → RED).

### 9.4 Maskeleme

| Veri | Maske | Fonksiyon |
|---|---|---|
| TC kimlik no | `394******22` (ilk 3, son 2) | `fn_maskele_tc` |
| Telefon | `0535 *** 57 45` (ilk 4, son 4) | `fn_maskele_telefon` |
| E-posta | `f***1@example.com` | `fn_maskele_email` |
| Ehliyet no | `***` | view içinde |
| Doğum / ehliyet tarihi | Yalnızca yaş ve `kiralayabilir` | view içinde |

**Neden view ile?** Maskeleme bir ön yüz işi olsaydı, ham veri veritabanından çıkmış olurdu ve başka bir araçla (psql, rapor aracı) bağlanan personel her şeyi görürdü. Burada şube personelinin `musteri` tablosunda **hiç yetkisi yoktur**; tek kapı maskeli view'dır. Ham veri veritabanından çıkmaz.

### 9.5 Güvenlik gösterimi (`/guvenlik-demo`)

Ön yüzde üç bölümlü bir sayfa bu mekanizmaları canlı gösterir. Sorgular sabittir, kullanıcıdan SQL alınmaz; bölüm C'deki yazma denemesi her zaman ROLLBACK ile biter.

**A — Maskeleme:** Aynı müşteriler, `yonetici1` ile `musteri` tablosundan (ham) ve `personel_ist` ile `v_musteri_maskeli`'den.

![Maskeleme: yönetici ham veriyi, personel maskeli veriyi görür](ekran_goruntuleri/23_guvenlik_a_maskeleme.png)

**B — RLS:** Aynı sorgu (`v_aktif_kiralamalar`), `personel_ist` ve `personel_ank` ile; `fn_aktif_kullanici_sube_id()` sonucu ve şube başına satır sayısı.

![RLS: iki personel aynı sorguyla farklı şubeleri görür](ekran_goruntuleri/24_guvenlik_b_rls.png)

**C — Yetki:** Seçilen kullanıcıyla `musteri` tablosuna SELECT ve `kiralama` tablosuna doğrudan INSERT denemesi; veritabanının gerçek hata mesajı (`42501 permission denied`).

![Yetki: doğrudan erişim veritabanında reddedilir](ekran_goruntuleri/25_guvenlik_c_yetki.png)

Aynı denemeler yönetici ile yapıldığında izin verilir (INSERT yine geri alınır):

![Yönetici için izin](ekran_goruntuleri/26_guvenlik_c_yonetici.png)

Ayrıntı: [`yetkilendirme.md`](yetkilendirme.md) (rol × nesne matrisi, bütün politikalar, test sonuçları)

---

## 10. Ön yüz

### 10.1 Teknolojiler

| Katman | Seçim | Neden |
|---|---|---|
| Çatı | Next.js 16 (App Router), React 19, TypeScript strict | Sunucu bileşenleri: veritabanı yalnızca sunucuda, tarayıcıya bağlantı bilgisi gitmez |
| Veritabanı sürücüsü | `pg` (ORM yok) | SQL metinleri açık ve denetlenebilir (`app/lib/sorgular/`); ders nesneleri doğrudan çağrılır |
| Görünüm | Tailwind CSS 4, shadcn/ui | Tema token'ları tek yerde |
| Form | react-hook-form + zod 4 | İstemci ve sunucu aynı şemayla doğrular |
| Tablo / grafik | TanStack Table 8, Recharts 3 | Sıralama, sayfalama; erişilebilir grafikler |
| Diğer | sonner (bildirim), date-fns (tr), lucide-react | |

**Oturum:** Giriş sayfasında 29 personelin hepsi, şubelere göre gruplanmış kartlarla listelenir. Seçilen kullanıcı HMAC ile imzalı, httpOnly bir çerezde tutulur. Her istekte imza doğrulanır, kullanıcı beyaz listede aranır.

### 10.2 Tasarım dili

- **Kiremit / bej palet:** ana renk kiremit `#b4532a`, zemin bej `#f6efe6`, metin koyu kahve `#3a2a20`. Durum renkleri: zeytin (başarı), hardal (uyarı), bordo (hata), petrol mavisi (bilgi). Bütün metin/zemin çiftleri WCAG AA kontrastını sağlar (`app/scripts/kontrast.mjs`).
- **Yazı tipleri:** başlıklar Fraunces (serif), gövde Plus Jakarta Sans, plaka ve SQL JetBrains Mono.
- **Grafikler:** şube renkleri ayrı, renk körlüğü simülasyonunda denetlenmiş bir kategorik paletten gelir ve şubeye bağlıdır (sıralamaya göre değişmez). Her grafikte lejant ve tablo görünümü vardır.
- Her sayfada yükleniyor, boş, hata ve **yetki yok** durumları; klavye ile kullanım; 390 px mobil genişlikte yatay taşma yok.

![Giriş](ekran_goruntuleri/01_giris.png)

### 10.3 Sayfalar ve kullandıkları veritabanı nesneleri

| Sayfa | View / MV | Fonksiyon | Procedure / komut | Rol |
|---|---|---|---|---|
| `/panel` | `v_aktif_kiralamalar`, `v_geciken_iadeler`, `v_musait_araclar`, `v_bakimi_yaklasan_araclar`, `mv_sube_aylik_gelir`, `v_odeme_ozeti` | — | — | Herkes (role göre kartlar) |
| `/araclar` | `v_musait_araclar` | `fn_arac_musait_mi`, `fn_kiralama_ucreti`, `fn_indirim_orani` | — | Yönetici, personel |
| `/kiralama/yeni` | `v_musait_araclar`, `v_musteri_maskeli` | `fn_arac_musait_mi`, `fn_kiralama_ucreti`, `fn_indirim_orani` | `sp_musteri_ekle`, `sp_kiralama_olustur` | Yönetici, personel |
| `/kiralamalar` | `v_aktif_kiralamalar` | `fn_gecikme_cezasi` | `sp_arac_iade`, `sp_kiralama_iptal` | Yönetici, personel |
| `/geciken-iadeler` | `v_geciken_iadeler` | `fn_gecikme_cezasi` | `sp_arac_iade` | Yönetici, personel |
| `/bakim` | `v_bakimi_yaklasan_araclar` | — | — | Yönetici, personel |
| `/musteriler` | `v_musteri_maskeli`, `v_musteri_kiralama_gecmisi` | (maske fonksiyonları view içinde) | `sp_musteri_ekle` | Yönetici, personel |
| `/raporlar` (+ CSV) | `mv_sube_aylik_gelir`, `v_odeme_ozeti` | — | `REFRESH MATERIALIZED VIEW CONCURRENTLY` | Yönetici, muhasebe |
| `/guvenlik-demo` | `v_musteri_maskeli`, `v_aktif_kiralamalar` | `fn_aktif_kullanici_sube_id` | Reddedilen `INSERT` (ROLLBACK) | Herkes |

Bu tablo kaynak koddan doğrulandı (`docs/kontrol_listesi.md`, İster 10). Menü role göre gizlenir, ama bu yalnızca kolaylıktır; asıl engel veritabanıdır.

### 10.4 Ekran görüntüleri

**Panel (şube personeli):** RLS sayesinde yalnızca İstanbul Kadıköy'ün sayıları.

![Panel — personel_ist](ekran_goruntuleri/02_panel_personel.png)

**Müsait araçlar:** filtreler, fiyat ve indirim önizlemesi (`fn_kiralama_ucreti`, `fn_indirim_orani`).

![Araçlar](ekran_goruntuleri/03_araclar.png)

**Kiralama sihirbazı:** araç → müşteri (maskeli) → tarih → özet. Tarih adımında `fn_arac_musait_mi` ile müsaitlik ve ücret anında gösterilir.

![Sihirbaz — araç](ekran_goruntuleri/05_sihirbaz_adim1.png)

![Sihirbaz — müşteri](ekran_goruntuleri/06_sihirbaz_adim2.png)

![Sihirbaz — özet](ekran_goruntuleri/07_sihirbaz_ozet.png)

![Kiralama oluşturuldu](ekran_goruntuleri/08_kiralama_olustu.png)

**Tarih çakışması:** iki sekmede aynı araç aynı tarihlere kiralanmaya çalışıldı. İkinci işlem veritabanında reddedildi (`23P01`, Kural 1).

![Çakışma hatası](ekran_goruntuleri/09_cakisma_hatasi.png)

**Başka şubenin aracı:** `personel_ist`, Ankara aracını (#62) adres çubuğuyla sihirbaza getirmeye çalıştığında araç listede yoktur: `v_musait_araclar` RLS ile yalnızca İstanbul satırlarını döndürür. Procedure ayrıca reddeder (`42501`, Kural 7); bu yol `tests/yetki_testleri.sh` içinde test edilir.

![Başka şube aracı](ekran_goruntuleri/11_baska_sube_araci.png)

**Aktif kiralamalar, iptal ve iade:**

![Aktif kiralamalar](ekran_goruntuleri/12_kiralamalar.png)

![İptal penceresi](ekran_goruntuleri/10_iptal_penceresi.png)

**Geciken iadeler ve ceza önizlemesi:** ceza `fn_gecikme_cezasi` ile, kiralamadaki tarihsel günlük ücretin %150'si üzerinden hesaplanır.

![Geciken iadeler](ekran_goruntuleri/13_geciken_iadeler.png)

![İade ve ceza önizlemesi](ekran_goruntuleri/14_iade_ceza_onizleme.png)

**Bakım (Kural 9):**

![Bakım](ekran_goruntuleri/15_bakim.png)

**Müşteriler:** personel maskeli görür ve kiralama geçmişi bölümünde veritabanının reddini görür; yönetici maskesiz kaydı da görür.

![Müşteriler — personel](ekran_goruntuleri/16_musteriler_personel.png)

![Müşteriler — yönetici](ekran_goruntuleri/18_musteriler_yonetici.png)

**Yönetici paneli ve raporlar:** materialized view'dan şube × ay gelir; "Raporu yenile" yalnızca yöneticide.

![Panel — yönetici](ekran_goruntuleri/17_panel_yonetici.png)

![Raporlar](ekran_goruntuleri/19_raporlar.png)

**Muhasebe:** panelde yalnızca finansal kartlar; müşteri sayfası adres çubuğundan açıldığında veritabanı `42501` ile reddeder ve yetki ekranı gösterilir.

![Panel — muhasebe](ekran_goruntuleri/20_panel_muhasebe.png)

![Yetki yok — muhasebe](ekran_goruntuleri/21_yetki_yok_muhasebe.png)

**Mobil (390 px):**

![Mobil panel](ekran_goruntuleri/27_mobil_panel.png) ![Mobil menü](ekran_goruntuleri/28_mobil_menu.png)

Kurulum ve mimari: [`../app/README.md`](../app/README.md)

---

## 11. Sonuç ve olası geliştirmeler

### 11.1 Sonuç

Dersin on isterinin hepsi karşılandı ve katalogdan doğrulandı (`docs/kontrol_listesi.md`): 9 tablo, 53 kısıt (5 tür), 29 index, 8 view + 1 MV, 4 procedure, 9 fonksiyon, 4 rol + 4 demo kullanıcı, 7 RLS politikası ve bu nesneleri kullanan bir ön yüz.

Projenin ana fikri, kuralların **veritabanında** korunmasıdır. Ön yüz bunun kanıtı olarak kullanıldı: menüde gizlenen bir sayfa adres çubuğundan açıldığında, ya da iki sekmede aynı araç kiralandığında, reddeden ön yüz değil veritabanıdır ve ekranda veritabanının gerçek hata kodu görünür.

Doğrulama: sıfırdan kurulum hatasız; veri, fonksiyon ve view testlerinde bütün kontroller 0 hata; procedure testleri 45/45; yetki testleri 60/60; ön yüzde lint ve build temiz.

### 11.2 Bilinen sınırlamalar

- **Erken iade:** Kural 1 tamamlanmış kiralamaları da saydığı için, erken iade edilen kiralama planlanan aralığını korur; araç planlanan bitişe kadar yeniden kiralanamaz. Çözüm: iadede kiralamanın aralığını `iade_tarihi` ile kısaltmak (EXCLUDE ifadesi `COALESCE(iade_tarihi, bitis)` kullanacak şekilde).
- **Sihirbaz:** Yalnızca bugün müsait araçları listeler; şu an kirada olan bir araç ileri bir tarih için sihirbazdan ayrılamaz.
- **Maskeli view maliyeti:** `security_barrier` yüzünden geciken iadeler sorgusunda 10.000 müşterinin tamamı maskeleniyor (~35 ms).
- **MV yenilenme zamanı** PostgreSQL'de tutulmaz; ön yüz bellekte tutar ve sunucu yeniden başlayınca sıfırlanır.
- **Nesne sahibi süper kullanıcı:** Kurulum `postgres` ile yapılır; DEFINER nesneler bu yüzden süper kullanıcı yetkisiyle çalışır.
- **`bakim` tablosunda RLS yok:** Şube personeli bakım kayıtlarını yalnızca RLS'li `v_bakimi_yaklasan_araclar` üzerinden görür; tabloya doğrudan erişimi zaten yoktur.
- **IDENTITY boşlukları:** ROLLBACK edilen işlemler (örn. güvenlik gösterimindeki INSERT denemesi) sayaçları geri almaz; kiralama numaralarında boşluk oluşur. Bu PostgreSQL'in beklenen davranışıdır.

### 11.3 Olası geliştirmeler

1. **Ayrı nesne sahibi rolü:** Nesneleri `NOLOGIN`, süper kullanıcı olmayan bir `arac_kiralama_sahip` rolüne vermek. DEFINER nesnelerin yetkisi bu rolün yetkisiyle sınırlanır ve sahibin yetkisiyle çalışan view'lar RLS'i atlamaz (`FORCE ROW LEVEL SECURITY` ile birlikte).
2. **Erken iadede aralığın kısaltılması** (yukarıda).
3. **Maskeleme fonksiyonlarını inline edilebilir SQL fonksiyonlarına çevirmek** ve maske maliyetini sonuç satırlarıyla sınırlamak.
4. **MV'nin zamanlanmış yenilenmesi:** `pg_cron` ile her gece; yenileme zamanının bir tabloda tutulması.
5. **Denetim izi (audit):** Kiralama, iade ve iptal işlemlerini kimin, ne zaman yaptığını trigger ile ayrı bir tabloya yazmak.
6. **Ödeme ayrıntısı:** Parçalı ödeme ve iade (geri ödeme) akışları için ayrı procedure.
7. **Gerçek kimlik doğrulama:** Demo kartları yerine parola ya da kurumsal oturum açma; personel eklenip ayrıldığında veritabanı rolünün ve ön yüz listesinin otomatik güncellenmesi.
8. **Bölümleme (partitioning):** Kiralama ve ödeme tablolarının yıllara göre bölünmesi; çok büyük ödeme tablosunda `odeme_zamani` için BRIN index.

---

## Ek: Belgeler

| Belge | İçerik |
|---|---|
| [`kontrol_listesi.md`](kontrol_listesi.md) | İster bazında katalogdan alınmış sayılar ve kanıt dosyaları |
| [`is_kurallari.md`](is_kurallari.md) | Kuralların korunma mekanizmaları |
| [`er_diyagrami.md`](er_diyagrami.md), [`er_diyagrami.dbml`](er_diyagrami.dbml) | ER diyagramı, anahtar stratejisi |
| [`normalizasyon.md`](normalizasyon.md) | UNF → 3NF anlatımı |
| [`performans.md`](performans.md) | Index ve MV ölçümleri |
| [`viewlar.md`](viewlar.md) | View'lar ve güvenlik seçenekleri |
| [`procedureler.md`](procedureler.md) | Procedure akışları ve hata kodları |
| [`yetkilendirme.md`](yetkilendirme.md) | Roller, RLS, maskeleme, ön yüz bağlantı mimarisi |
| [`sunum_notlari.md`](sunum_notlari.md) | 10 dakikalık sunum ve canlı demo |
