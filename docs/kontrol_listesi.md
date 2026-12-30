# Ders İsterleri — Kontrol Listesi

Sayılar sıfırdan kurulmuş veritabanından, katalog sorgulanarak alındı (`information_schema`, `pg_catalog`; 2026-12-08). Sorgular `tests/kontrol_listesi.sql` dosyasındadır ve her zaman yeniden çalıştırılabilir:

```powershell
Get-Content tests\kontrol_listesi.sql | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
```

`btree_gist` eklentisinin nesneleri sayılmaz (yalnızca projenin kendi nesneleri).

## Özet

| # | İster | Hedef | Gerçek | Durum | Kanıt |
|---|---|---|---|:---:|---|
| 1 | Varlık (tablo) | ≥ 6 | **9 tablo** | ✔ | `sql/01_tablolar.sql` |
| 2 | Normalizasyon içeren ER modeli | 3NF | 9 tablo 3NF (BCNF); tek bilinçli sapma kontrollü türetilmiş alanlar | ✔ | `docs/normalizasyon.md`, `docs/er_diyagrami.md`, `docs/er_diyagrami.dbml` |
| 3 | Anahtar ve veri bütünlüğü stratejisi | IDENTITY PK, isimli FK, silme kuralları | 9 IDENTITY PK, 9 FK hepsi `ON DELETE RESTRICT` | ✔ | `sql/01_tablolar.sql`, `sql/02_kisitlar.sql`, `docs/er_diyagrami.md` |
| 4 | Kısıt | ≥ 5 kısıt, ≥ 3 tür | **53 kısıt, 5 tür** (+ 59 NOT NULL, 7 DEFAULT) | ✔ | `sql/02_kisitlar.sql`, `sql/01_tablolar.sql` |
| 5 | Sorgu performansı | index türleri + MV + önce/sonra ölçümü | 29 index (10'u 07'de); B-tree, composite, partial, GiST, unique; 1 MV | ✔ | `sql/07_indexler.sql`, `sql/05_viewlar.sql`, `perf/`, `docs/performans.md` |
| 6 | Stored procedure | ≥ 2 | **4** | ✔ | `sql/06_procedurelar.sql`, `docs/procedureler.md` |
| 7 | View | ≥ 5 | **8 view + 1 materialized view** | ✔ | `sql/05_viewlar.sql`, `docs/viewlar.md` |
| 8 | Kullanıcı tanımlı fonksiyon | ≥ 2 | **9** (8'i 04'te, 1'i 08'de) | ✔ | `sql/04_fonksiyonlar.sql`, `sql/08_roller_yetkiler.sql` |
| 9 | Yetkilendirme ve maskeleme | roller, GRANT/REVOKE, RLS, maske | 3 grup rolü, 1 uygulama rolü, 4 demo kullanıcı, 7 RLS politikası, 3 maske fonksiyonu, 2 maskeli view | ✔ | `sql/08_roller_yetkiler.sql`, `docs/yetkilendirme.md`, `tests/yetki_testleri.sh` |
| 10 | Ön yüz | veritabanı yetkileriyle | Next.js; `app_kullanici` + `SET LOCAL ROLE`; 10 sayfa + CSV | ✔ | `app/`, `app/README.md` |

## Doğrulama sonuçları (2026-12-08)

| Kontrol | Sonuç | Dosya |
|---|---|---|
| Sıfırdan kurulum | `./kur.sh` hatasız (01–08) | `kur.sh`, `kur.ps1` |
| Test verisi ve iş kuralları | 14 `_hata` sütununun hepsi 0 | `tests/veri_dogrulama.sql` |
| Fonksiyonlar | Bütün `sonuc` sütunları OK; hata durumları beklenen SQLSTATE ile (`P0002`, `22004`) | `tests/fonksiyon_testleri.sql` |
| View'lar | 21 `_hata` sütununun hepsi 0; MV ile view aynı sonucu veriyor; CONCURRENTLY yenileme başarılı | `tests/view_testleri.sql` |
| Procedure'ler | **45/45 OK** | `tests/procedure_testleri.sql` |
| Yetki ve RLS | **60/60 OK** (demo kullanıcıların kendi adıyla ve ön yüz yolu `app_kullanici` + `SET ROLE` ile) | `tests/yetki_testleri.sh`, `tests/sonuclar/yetki_ozet.md` |
| Ön yüz | `npm run lint` 0 bulgu, `npm run build` başarılı; uçtan uca akışlar tarayıcıda denendi | `app/`, `docs/ekran_goruntuleri/` |

## İster 1 — Tablolar: 9 ✔

```
arac, bakim, kiralama, marka, model, musteri, odeme, personel, sube
```

## İster 3 ve 4 — Anahtarlar ve kısıtlar: 53 kısıt, 5 tür ✔

| Tür | Adet | Örnek |
|---|---:|---|
| CHECK | 26 | `chk_kiralama_sure` (Kural 4), `chk_kiralama_iade_km` (Kural 8), `chk_arac_durum` |
| PRIMARY KEY | 9 | `pk_kiralama` (`kiralama_id INTEGER GENERATED ALWAYS AS IDENTITY`) |
| FOREIGN KEY | 9 | `fk_kiralama_arac` … hepsi `ON DELETE RESTRICT`, `ON UPDATE NO ACTION` |
| UNIQUE | 8 | `uq_musteri_tc_no`, `uq_arac_plaka`, `uq_model_marka_ad` (bileşik) |
| EXCLUDE | 1 | `ex_kiralama_arac_tarih_cakismasi` (GiST, Kural 1) |
| **Toplam** | **53** | Hepsi önekli adlandırılmış (`pk_ fk_ uq_ chk_ ex_`): katalogda doğrulandı |

Bunlara ek olarak kolon düzeyinde **59 NOT NULL** ve **7 DEFAULT** (`durum`, `ceza_tutari`, `kayit_tarihi`, `olusturma_zamani`, `odeme_zamani` …) vardır. PostgreSQL 17 bunları `pg_constraint`'te değil, kolon özelliği olarak tutar; yukarıdaki 53'e dahil değildir.

## İster 5 — Index'ler: 29 ✔

| Yöntem | Tür | Adet | Adlar |
|---|---|---:|---|
| btree | PK (kısıtla gelir) | 9 | `pk_*` |
| btree | UNIQUE (kısıtla gelir) | 8 | `uq_*` |
| btree | Tek kolon (07) | 7 | `ix_arac_model_id`, `ix_arac_sube_id`, `ix_bakim_arac_id`, `ix_kiralama_musteri_id`, `ix_kiralama_personel_id`, `ix_odeme_kiralama_id`, `ix_odeme_odeme_zamani` |
| btree | **Partial** (07) | 2 | `ix_kiralama_bitis_aktif` (`WHERE durum = 'aktif'`), `ix_arac_sube_model_musait` (`WHERE durum = 'musait'`) |
| btree | **Composite** (07) | 1 | `ix_kiralama_arac_baslangic (arac_id, baslangic DESC)` |
| btree | Unique, MV üzerinde (05) | 1 | `uq_mv_sube_aylik_gelir` (CONCURRENTLY yenileme için) |
| **gist** | EXCLUDE (kısıtla gelir) | 1 | `ex_kiralama_arac_tarih_cakismasi` |

**Materialized view:** `mv_sube_aylik_gelir`. **Önce/sonra ölçümü:** `perf/olcum.sh` → `perf/sonuclar/once/`, `perf/sonuclar/sonra/`, `perf/sonuclar/ozet.md`. Öne çıkanlar: müşteri geçmişi 90,5 → 0,32 ms (281×), plakaya göre kiralamalar 7,6 → 0,47 ms (16×), son 30 gün ödemeleri 11,1 → 0,85 ms (13×), aylık gelir raporu view 93,7 ms → MV 0,09 ms (~1.000×). Ayrıntı: `docs/performans.md`.

## İster 7 — View'lar: 8 + 1 MV ✔

| View | security_invoker | security_barrier | Not |
|---|:---:|:---:|---|
| `v_musait_araclar` | ✔ | | RLS ile şubeye süzülür |
| `v_aktif_kiralamalar` | ✔ | | RLS ile şubeye süzülür |
| `v_geciken_iadeler` | ✔ | | RLS ile şubeye süzülür |
| `v_bakimi_yaklasan_araclar` | ✔ | | RLS ile şubeye süzülür (Kural 9) |
| `v_musteri_maskeli` | | ✔ | Maskeleme; sahibin yetkisiyle çalışır |
| `v_musteri_kiralama_gecmisi` | | ✔ | Maskeli müşteri özeti |
| `v_odeme_ozeti` | | | Muhasebe |
| `v_sube_aylik_gelir` | | | Gelir raporu (güncel) |
| `mv_sube_aylik_gelir` | — | — | **Materialized view** (aynı tanım, önceden hesaplanmış) |

## İster 6 — Procedure'ler: 4 ✔

| Procedure | Parametreler | Güvenlik |
|---|---|---|
| `sp_kiralama_olustur` | `p_arac_id, p_musteri_id, p_personel_id, p_baslangic, p_bitis, INOUT p_kiralama_id` | SECURITY DEFINER |
| `sp_arac_iade` | `p_kiralama_id, p_iade_km, p_odeme_yontemi, p_kart_son4` | SECURITY DEFINER |
| `sp_kiralama_iptal` | `p_kiralama_id, p_neden` | SECURITY DEFINER |
| `sp_musteri_ekle` | `p_tc_no, p_ad, p_soyad, p_dogum_tarihi, p_telefon, p_ehliyet_no, p_ehliyet_tarihi, p_email, INOUT p_musteri_id` | SECURITY DEFINER |

## İster 8 — Kullanıcı tanımlı fonksiyonlar: 9 ✔

| Fonksiyon | Parametreler | Güvenlik | Volatility | Dosya |
|---|---|---|---|---|
| `fn_indirim_orani` | `p_gun` | INVOKER | IMMUTABLE | 04 |
| `fn_kiralama_ucreti` | `p_arac_id, p_baslangic, p_bitis` | INVOKER | STABLE | 04 |
| `fn_arac_musait_mi` | `p_arac_id, p_baslangic, p_bitis` | INVOKER | STABLE | 04 |
| `fn_gecikme_cezasi` | `p_kiralama_id, p_iade_tarihi` | INVOKER | STABLE | 04 |
| `fn_oturum_personeli` | — | INVOKER | STABLE | 04 |
| `fn_maskele_tc` | `p_tc` | INVOKER | IMMUTABLE | 04 |
| `fn_maskele_telefon` | `p_tel` | INVOKER | IMMUTABLE | 04 |
| `fn_maskele_email` | `p_email` | INVOKER | IMMUTABLE | 04 |
| `fn_aktif_kullanici_sube_id` | — | **DEFINER** | STABLE | 08 (RLS yardımcısı) |

## İster 9 — Roller, yetkiler, RLS ✔

### Roller ve üyelikler

| Rol | Giriş | Üyesi olduğu | Not |
|---|:---:|---|---|
| `rol_yonetici` | | — | Grup rolü |
| `rol_sube_personeli` | | — | Grup rolü |
| `rol_muhasebe` | | — | Grup rolü |
| `yonetici1` | ✔ | `rol_yonetici` | Demo kullanıcı |
| `personel_ist` | ✔ | `rol_sube_personeli` | Demo kullanıcı (İstanbul Kadıköy) |
| `personel_ank` | ✔ | `rol_sube_personeli` | Demo kullanıcı (Ankara Çankaya) |
| `muhasebe1` | ✔ | `rol_muhasebe` | Demo kullanıcı |
| `yonetici_ank`, `_izm`, `_ant`, `_bur`, `_tra` | ✔ | `rol_yonetici` | Diğer şubelerin yöneticileri |
| `personel_<il>`, `personel_<il>N` (20 kullanıcı) | ✔ | `rol_sube_personeli` | Diğer şube personeli |
| `app_kullanici` | ✔ | 29 demo kullanıcının hepsi, **INHERIT FALSE, SET TRUE** | Ön yüzün bağlandığı rol |

### Nesne yetkileri

| Rol | Tablo/view sayısı | Yetki | Kolon bazlı |
|---|---:|---|---|
| `rol_yonetici` | 17 | Hepsi | — |
| `rol_sube_personeli` | 11 | SELECT | `personel(personel_id, sube_id, ad, soyad)` |
| `rol_muhasebe` | 3 | SELECT | `kiralama(kiralama_id, baslangic, bitis, durum, toplam_ucret, ceza_tutari)` |
| `app_kullanici` | 14 | SELECT | `personel(personel_id, sube_id, ad, soyad, db_kullanici)` |

- `musteri` tablosunda SELECT yetkisi **yalnızca** `rol_yonetici`'de (katalogda doğrulandı). Diğer roller müşteriyi `v_musteri_maskeli` üzerinden görür.
- Hiçbir rol (yönetici dışında) tablolara INSERT/UPDATE/DELETE yapamaz; yazma yalnızca procedure'lerle olur.
- EXECUTE: 4 procedure ve hesap/maske fonksiyonları yönetici, şube personeli ve `app_kullanici`'de; `fn_oturum_personeli` yalnızca yöneticide (procedure'ler içinden sahibinin yetkisiyle çağrılır); `fn_aktif_kullanici_sube_id` yönetici ve şube personelinde. PUBLIC'ten hepsi geri alındı.

### RLS: 2 tabloda 7 politika

| Tablo | Politika | Komut | Rol | Koşul |
|---|---|---|---|---|
| `arac` | `pol_arac_yonetici` | ALL | `rol_yonetici` | `true` |
| `arac` | `pol_arac_sube_personeli` | SELECT | `rol_sube_personeli` | `sube_id = fn_aktif_kullanici_sube_id()` |
| `arac` | `pol_arac_uygulama` | SELECT | `app_kullanici` | `true` |
| `kiralama` | `pol_kiralama_yonetici` | ALL | `rol_yonetici` | `true` |
| `kiralama` | `pol_kiralama_sube_personeli` | SELECT | `rol_sube_personeli` | aracın şubesi = `fn_aktif_kullanici_sube_id()` |
| `kiralama` | `pol_kiralama_muhasebe` | SELECT | `rol_muhasebe` | `true` |
| `kiralama` | `pol_kiralama_uygulama` | SELECT | `app_kullanici` | `true` |

### Maskeleme

`fn_maskele_tc` (`394******22`), `fn_maskele_telefon` (`0535 *** 57 45`), `fn_maskele_email` (`f***1@example.com`); bunları kullanan `v_musteri_maskeli` ve `v_musteri_kiralama_gecmisi`.

## İster 10 — Ön yüz: sayfa → veritabanı nesnesi ✔

Bu tablo `app/README.md`'deki tabloyla karşılaştırıldı. Her sayfanın import zincirindeki SQL metinleri (`app/lib/sorgular/`) taranıp nesne adları çıkarıldı; README'de yazan her nesne kodda bulundu, eksik ya da fazla yok.

| Sayfa | View / MV | Fonksiyon | Procedure / komut |
|---|---|---|---|
| `/giris` | — (`personel`, `sube`; `app_kullanici` ile) | — | — |
| `/panel` | `v_aktif_kiralamalar`, `v_geciken_iadeler`, `v_musait_araclar`, `v_bakimi_yaklasan_araclar`, `mv_sube_aylik_gelir`, `v_odeme_ozeti` | — | — |
| `/araclar` | `v_musait_araclar` | `fn_arac_musait_mi`, `fn_kiralama_ucreti`, `fn_indirim_orani` | — |
| `/kiralama/yeni` | `v_musait_araclar`, `v_musteri_maskeli` | `fn_arac_musait_mi`, `fn_kiralama_ucreti`, `fn_indirim_orani` | `sp_musteri_ekle`, `sp_kiralama_olustur` |
| `/kiralamalar` | `v_aktif_kiralamalar` | `fn_gecikme_cezasi` | `sp_arac_iade`, `sp_kiralama_iptal` |
| `/geciken-iadeler` | `v_geciken_iadeler` | `fn_gecikme_cezasi` | `sp_arac_iade` |
| `/bakim` | `v_bakimi_yaklasan_araclar` | — | — |
| `/musteriler` | `v_musteri_maskeli`, `v_musteri_kiralama_gecmisi` | (`fn_maskele_*` view içinde) | `sp_musteri_ekle` |
| `/raporlar` | `mv_sube_aylik_gelir`, `v_odeme_ozeti` | — | `REFRESH MATERIALIZED VIEW CONCURRENTLY` |
| `/raporlar/csv` | `mv_sube_aylik_gelir` | — | — |
| `/guvenlik-demo` | `v_musteri_maskeli`, `v_aktif_kiralamalar` (+ `musteri`, `kiralama` reddedilen denemeler) | `fn_aktif_kullanici_sube_id` | `INSERT` (reddedilir, her zaman ROLLBACK) |

Kullanılan: 8 view'ın 7'si (`v_sube_aylik_gelir` yalnızca performans karşılaştırmasında), MV, 4 procedure'ün 4'ü, 9 fonksiyonun 8'i (`fn_oturum_personeli` procedure'ler içinden dolaylı olarak).
