# Araç Kiralama Sistemi

PostgreSQL tabanlı veritabanı dersi projesi. Çok şubeli bir araç kiralama işletmesinin şubelerini, personelini, araç filosunu, müşterilerini, kiralamalarını, ödemelerini ve bakımlarını yönetir.

İş kuralları uygulama kodunda değil, **veritabanında** korunur:

- Tarih çakışması EXCLUDE kısıtıyla engellenir.
- Ücret ve ceza fonksiyonlarla hesaplanır.
- Kiralama, iade ve iptal SECURITY DEFINER procedure'lerle yapılır.
- Personel yalnızca kendi şubesini görür (satır düzeyi güvenlik, RLS).
- Müşteri kişisel verisi maskeli view'larla gizlenir.

Next.js ile yazılmış ön yüz bu nesneleri çağırır ve her işlemi giriş yapan kullanıcının veritabanı rolüyle çalıştırır.

| | |
|---|---|
| Tablo | 9 |
| Kısıt | 53 (PK, FK, UNIQUE, CHECK, EXCLUDE) |
| View | 8 + 1 materialized view |
| Procedure | 3 |
| Fonksiyon | 9 |
| Index | 29 (B-tree, composite, partial, GiST) |
| RLS politikası | 7 |
| Test verisi | 10.000 müşteri, 200 araç, ~50.500 kiralama, ~67.000 ödeme |

Ders raporu: [`docs/rapor.md`](docs/rapor.md). İster kontrol listesi: [`docs/kontrol_listesi.md`](docs/kontrol_listesi.md).

## Gereksinimler

- **Docker Desktop** (PostgreSQL 17 container'da çalışır; bilgisayarda psql kurulu olması gerekmez)
- **Node.js 20.9+** (ön yüz için; geliştirmede 22.15 kullanıldı)
- **Windows:** PowerShell 5.1 (`kur.ps1`) ya da Git Bash (`kur.sh`). **macOS/Linux:** bash (`kur.sh`)
- Yaklaşık 2 GB boş disk (Docker imajı ve veritabanı)

## Kurulum

### 1. Ortam değişkenleri

```powershell
Copy-Item .env.example .env      # Git Bash: cp .env.example .env
```

`.env` içinde:

- `POSTGRES_PASSWORD`: süper kullanıcı şifresi (yalnızca kurulum betikleri kullanır).
- `POSTGRES_PORT`: bilgisayarda 5432'yi kullanan başka bir PostgreSQL varsa `5433` yapın.
- `DEMO_SIFRE`: demo kullanıcıların ve `app_kullanici`'nin şifresi (yalnızca geliştirme).
- `SESSION_SECRET`: ön yüz oturum çerezinin imza anahtarı, en az 32 karakter. Üretmek için:
  `node -e "console.log(require('crypto').randomBytes(32).toString('base64url'))"`

Yorumlar ayrı satıra yazılmalıdır; satır sonundaki yorum değerin parçası sayılır. `.env` git'e girmez.

### 2. Veritabanı

```powershell
docker compose up -d     # PostgreSQL 17'yi başlat
.\kur.ps1                # şemayı sil, sql/01..08'i sırayla çalıştır (~30 sn)
```

Git Bash / macOS / Linux: `./kur.sh`. Yalnızca ilk N dosyayı kurmak için: `.\kur.ps1 03`.

> **Uyarı:** Kurulum `DROP SCHEMA public CASCADE` ile **bütün veriyi siler** ve sıfırdan kurar. İlk hatada durur ve hatanın hangi dosyada olduğunu yazar.

### 3. Ön yüz

```powershell
cd app
npm install
npm run dev              # http://localhost:3000
```

Production için: `npm run build`, ardından `npm run start`. Ayrıntılar: [`app/README.md`](app/README.md).

### 4. Testler (isteğe bağlı)

```powershell
# Test verisi ve iş kuralları ("..._hata" sütunları 0 olmalı)
Get-Content tests\veri_dogrulama.sql     | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
# Fonksiyon, view, procedure testleri ("sonuc" sütunları OK olmalı)
Get-Content tests\fonksiyon_testleri.sql | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
Get-Content tests\view_testleri.sql      | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
Get-Content tests\procedure_testleri.sql | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
# İster kontrol listesi sayıları (katalog sorguları)
Get-Content tests\kontrol_listesi.sql    | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
```

Git Bash ile:

```bash
./tests/yetki_testleri.sh   # yetki ve RLS (55 test); sonuçlar tests/sonuclar/
./perf/olcum.sh             # index önce/sonra ölçümü (~40 sn); sonuçlar perf/sonuclar/
```

## Demo kullanıcılar

Ön yüzde giriş sayfasındaki kartlardan seçilir; şifre sorulmaz. Veritabanına doğrudan bağlanmak için şifre `DEMO_SIFRE`'dir.

| Kullanıcı | Personel | Rol | Şube | Görebildikleri |
|---|---|---|---|---|
| `yonetici1` | Ömer Şen | `rol_yonetici` | İstanbul Kadıköy | Her şey; maskesiz müşteri kaydı; rapor yenileme |
| `personel_ist` | Hasan Kara | `rol_sube_personeli` | İstanbul Kadıköy | Yalnızca kendi şubesi (RLS); kiralama, iade, iptal; maskeli müşteri |
| `personel_ank` | Ali Avcı | `rol_sube_personeli` | Ankara Çankaya | Yalnızca kendi şubesi (RLS) |
| `muhasebe1` | Damla Kaplan | `rol_muhasebe` | İstanbul Kadıköy | Ödeme ve gelir raporları |

Diğer 25 personelin de hesabı vardır: şube yöneticileri `yonetici_<il>` (`rol_yonetici`, tüm şubeleri görür), şube personeli `personel_<il>`, `personel_<il>2`, … (`rol_sube_personeli`, yalnızca kendi şubesi). `<il>`: `ist`, `ank`, `izm`, `ant`, `bur`, `tra`. Roller 08'de `personel.db_kullanici` kolonundan oluşturulur.

Ön yüz her zaman `app_kullanici` ile bağlanır ve her işlemde `SET LOCAL ROLE <kullanıcı>` yapar. `app_kullanici` bu kullanıcılara `WITH INHERIT FALSE, SET TRUE` ile üyedir, yani onlara geçebilir ama yetkilerini kendiliğinden taşımaz. Ayrıntı: [`docs/yetkilendirme.md`](docs/yetkilendirme.md).

## Klasör yapısı

```
sql/                     Kurulum bu sırayla çalıştırır
  01_tablolar.sql          9 tablo
  02_kisitlar.sql          PK, FK, UNIQUE, CHECK, EXCLUDE
  03_test_verisi.sql       Belirlenimli örnek veri (bugüne göre son 3 yıl)
  04_fonksiyonlar.sql      Ücret, indirim, müsaitlik, ceza, kimlik, maskeleme
  05_viewlar.sql           8 view + 1 materialized view
  06_procedurelar.sql      Kiralama, iade, iptal
  07_indexler.sql          10 index
  08_roller_yetkiler.sql   Roller, GRANT/REVOKE, RLS
tests/                   Doğrulama ve test betikleri (kurulumun parçası değil)
perf/                    Index önce/sonra ölçümü ve sonuçları
docs/                    Rapor, tasarım belgeleri, ekran görüntüleri
app/                     Ön yüz (Next.js)
kur.ps1, kur.sh          Kurulum betikleri (aynı davranış)
docker-compose.yml       PostgreSQL 17 (saat dilimi Europe/Istanbul)
```

## Belgeler

| Belge | İçerik |
|---|---|
| [`docs/rapor.md`](docs/rapor.md) | **Ders raporu** (bütün belgelerin özeti, ekran görüntüleriyle) |
| [`docs/kontrol_listesi.md`](docs/kontrol_listesi.md) | İsterler: katalogdan alınmış sayılar ve kanıt dosyaları |
| [`docs/sunum_notlari.md`](docs/sunum_notlari.md) | 10 dakikalık sunum, canlı demo senaryosu, olası sorular |
| [`docs/is_kurallari.md`](docs/is_kurallari.md) | 10 iş kuralı ve korunma mekanizmaları |
| [`docs/er_diyagrami.md`](docs/er_diyagrami.md), [`docs/er_diyagrami.dbml`](docs/er_diyagrami.dbml) | ER diyagramı, anahtar ve bütünlük stratejisi |
| [`docs/normalizasyon.md`](docs/normalizasyon.md) | UNF → 3NF ve bilinçli tasarım kararları |
| [`docs/performans.md`](docs/performans.md) | Index ve materialized view ölçümleri |
| [`docs/viewlar.md`](docs/viewlar.md) | View'lar, security_barrier / security_invoker |
| [`docs/procedureler.md`](docs/procedureler.md) | Procedure akışları, hata kodları, SECURITY DEFINER |
| [`docs/yetkilendirme.md`](docs/yetkilendirme.md) | Roller, RLS, maskeleme, ön yüz bağlantı mimarisi |
| [`app/README.md`](app/README.md) | Ön yüz kurulumu, sayfa → veritabanı nesnesi eşlemesi |
