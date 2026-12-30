# Araç Kiralama — Ön yüz

Ders isteri 10. Next.js ile yazılmış yönetim paneli. Güvenlik ön yüzde değil, **veritabanında** uygulanır: uygulama her zaman `app_kullanici` ile bağlanır ve her işlemde `SET LOCAL ROLE <demo kullanıcı>` yapar. Yetki, maskeleme ve satır düzeyi güvenlik (RLS) PostgreSQL'in kendi kurallarıyla çalışır.

## Gereksinimler

- Node.js 20.9 veya üstü (geliştirmede 22.15 kullanıldı)
- Çalışan ve kurulmuş veritabanı: kökte `docker compose up -d` ve `.\kur.ps1` (ya da `./kur.sh`)

## Kurulum

1. **Ortam değişkenleri.** Ön yüzün kendi `.env` dosyası **yoktur**. Değişkenler proje kökündeki `.env` dosyasından okunur (`next.config.ts` → `loadEnvConfig("..")`). Kökteki `.env.example` dosyasını `.env` olarak kopyalayın ve şunları doldurun:

   | Değişken | Açıklama |
   |---|---|
   | `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB` | Veritabanı adresi. Yerelde 5432 doluysa `5433` |
   | `APP_DB_USER` | Bağlanılan rol: `app_kullanici` |
   | `DEMO_SIFRE` | Demo kullanıcıların ve `app_kullanici`'nin şifresi (kurulumda 08'e geçen değer; yoksa `gelistirme`) |
   | `SESSION_SECRET` | Oturum çerezinin HMAC imzası için en az 32 karakterlik gizli anahtar. Üretmek için: `node -e "console.log(require('crypto').randomBytes(32).toString('base64url'))"` |

   Süper kullanıcı bilgileri (`POSTGRES_USER`, `POSTGRES_PASSWORD`) ön yüzde **kullanılmaz**.

2. **Çalıştırma.**

   ```powershell
   cd app
   npm install
   npm run dev          # http://localhost:3000 (geliştirme)
   # ya da
   npm run build
   npm run start        # http://localhost:3000 (production)
   ```

3. **Denetim.** `npm run lint` (ESLint, 0 bulgu) ve `npm run build` (TypeScript strict dahil) temiz geçer.

## Demo kullanıcılar

Giriş sayfasında 29 personelin hepsi, şubelere göre gruplanmış kartlarla listelenir; şifre sorulmaz. Aşağıdaki tablo örnek dört kullanıcıyı gösterir. Seçilen kullanıcı HMAC ile imzalı, httpOnly bir çerezde (8 saat) tutulur.

| Kullanıcı | Personel | Rol | Görebildikleri |
|---|---|---|---|
| `yonetici1` | Ömer Şen | `rol_yonetici` | Her şey; tüm şubeler; maskesiz müşteri kaydı; raporu yenileme |
| `personel_ist` | Hasan Kara | `rol_sube_personeli` | Yalnızca İstanbul Kadıköy şubesi (RLS); kiralama, iade, iptal; maskeli müşteri |
| `personel_ank` | Ali Avcı | `rol_sube_personeli` | Yalnızca Ankara Çankaya şubesi (RLS) |
| `muhasebe1` | Damla Kaplan | `rol_muhasebe` | Gelir raporları ve ödeme özeti; müşteri ve operasyon sayfalarında yetki ekranı |

Diğer 25 personelin de hesabı vardır: şube yöneticileri `yonetici_<il>` (`rol_yonetici`, tüm şubeleri görür), şube personeli `personel_<il>`, `personel_<il>2`, … (`rol_sube_personeli`, yalnızca kendi şubesi). `<il>`: `ist`, `ank`, `izm`, `ant`, `bur`, `tra`. Roller 08'de `personel.db_kullanici` kolonundan oluşturulur.

Menü role göre gizlenir, ama bu yalnızca kolaylıktır. Menüde olmayan bir sayfa adres çubuğundan açılırsa sorgu veritabanında `42501 permission denied` ile reddedilir ve gerçek hata mesajıyla "Bu sayfaya erişim yetkiniz yok" ekranı gösterilir.

## Sayfa → veritabanı nesnesi

Her sayfa, oturumdaki kullanıcının personel kaydını (`personel` ⨝ `sube`, `db_kullanici` eşleşmesi) `app_kullanici` yetkisiyle okur. Aşağıdaki tablo bunun dışında, **kullanıcının rolüyle** çalışan sorguları gösterir. Tablo koddan doğrulandı: her nesne ilgili sayfanın import zincirindeki SQL metinlerinde geçer (`lib/sorgular/`).

| Sayfa | Okunan | Çağrılan / yazılan | Kim kullanabilir |
|---|---|---|---|
| `/giris` | `personel`, `sube` (SET ROLE olmadan, `app_kullanici`) | — | Herkes |
| `/panel` | `v_aktif_kiralamalar`, `v_geciken_iadeler`, `v_musait_araclar`, `v_bakimi_yaklasan_araclar`, `mv_sube_aylik_gelir`, `v_odeme_ozeti` | — | Herkes; her kart ayrı işlemde okunur, rol görmediği kartları almaz |
| `/araclar` | `v_musait_araclar`, `sube` | `fn_arac_musait_mi`, `fn_kiralama_ucreti`, `fn_indirim_orani` | Yönetici, şube personeli |
| `/kiralama/yeni` | `v_musait_araclar`, `arac` ⨝ `model` ⨝ `marka` ⨝ `sube` (önizleme), `v_musteri_maskeli` | `fn_arac_musait_mi`, `fn_kiralama_ucreti`, `fn_indirim_orani`, **`CALL sp_musteri_ekle`**, **`CALL sp_kiralama_olustur`** | Yönetici, şube personeli |
| `/kiralamalar` | `v_aktif_kiralamalar`, `kiralama` ⨝ `arac` (iade önizlemesi) | `fn_gecikme_cezasi`, **`CALL sp_arac_iade`**, **`CALL sp_kiralama_iptal`** | Yönetici, şube personeli |
| `/geciken-iadeler` | `v_geciken_iadeler`, `kiralama` ⨝ `arac` (iade önizlemesi) | `fn_gecikme_cezasi`, **`CALL sp_arac_iade`** | Yönetici, şube personeli |
| `/bakim` | `v_bakimi_yaklasan_araclar` | — | Yönetici, şube personeli |
| `/musteriler` | `v_musteri_maskeli`, `v_musteri_kiralama_gecmisi` (yalnızca yönetici), `musteri` (maskesiz kayıt, yalnızca yönetici) | **`CALL sp_musteri_ekle`** | Yönetici, şube personeli (geçmiş bölümünde veritabanının reddi gösterilir) |
| `/raporlar` | `mv_sube_aylik_gelir`, `v_odeme_ozeti` | **`REFRESH MATERIALIZED VIEW CONCURRENTLY mv_sube_aylik_gelir`** (yönetici, PG17 `MAINTAIN` yetkisi) | Yönetici, muhasebe |
| `/raporlar/csv` | `mv_sube_aylik_gelir` | — | Yönetici, muhasebe |
| `/guvenlik-demo` | A: `musteri` (yonetici1) ve `v_musteri_maskeli` (personel_ist; içinde `fn_maskele_*`). B: `v_aktif_kiralamalar` + `fn_aktif_kullanici_sube_id()` (personel_ist ve personel_ank). C: `musteri` | C: `INSERT INTO kiralama` (seçilen kullanıcıyla; her zaman ROLLBACK) | Herkes |

## Mimari

```
app/
  proxy.ts                 Oturum çerezi yoksa /giris'e yönlendirir (Next.js 16'da middleware'in yeni adı)
  app/giris/               Demo kullanıcı kartları, girişYap / cikisYap Server Action'ları
  app/(uygulama)/          Oturum gerektiren sayfalar (layout: kenar menü, üst bar)
    */page.tsx             Sunucu bileşenleri: veriyi rolIleOku(...) ile okur
    kiralama/actions.ts    Server Action'lar: önizleme, kiralama, iade, iptal
    raporlar/actions.ts    Raporu yenile
    raporlar/csv/route.ts  CSV dışa aktarma (UTF-8 BOM, ";" ayırıcı)
  components/
    ui/                    shadcn/ui bileşenleri (tema token'larına uyarlandı)
    layout/                Kenar menü, mobil çekmece, üst bar, menü tanımı
    ortak/                 Veri tablosu (TanStack), KPI kartı, plaka, hata/boş/yetki ekranları, kod bloğu
    araclar/ kiralama/ takip/ raporlar/ guvenlik/ grafikler/   Sayfaya özel bileşenler
  lib/
    db.ts                  Havuz + withRole / uygulamaOlarak / denemeOlarak (YALNIZCA sunucu)
    auth/                  Beyaz liste (kullanicilar.ts), HMAC imza (imza.ts), oturum (oturum.ts)
    sorgular/              Bütün SQL metinleri, tipli fonksiyonlar ve arayüzler
    hatalar.ts             SQLSTATE → Türkçe mesaj eşlemesi
    eylem.ts               Server Action ortak gövdesi (oturumu yeniden doğrular)
    semalar.ts             zod şemaları (form doğrulaması)
    bicim.ts               Para (TRY), tarih (dd.MM.yyyy), göreli zaman (date-fns tr)
  scripts/
    kontrast.mjs           Tema renk çiftleri için WCAG kontrast denetimi
```

### Veritabanı erişim kuralları

- Veritabanına **yalnızca sunucuda** bağlanılır (`import "server-only"`). Tarayıcıya hiçbir bağlantı bilgisi gitmez.
- `withRole(kullanici, is)`: `BEGIN` → `SET LOCAL statement_timeout = '15s'` → `SET LOCAL ROLE "<kullanıcı>"` → sorgular → `COMMIT` (hata: `ROLLBACK`). `SET LOCAL` işlem bitince geri alındığından havuzdaki bağlantı bir sonraki isteğe başka bir rolle geçmez.
- **Rol adı** SQL'e yalnızca sabit beyaz listedeki (`lib/auth/kullanicilar.ts`) adlardan biri olarak ve `escapeIdentifier` ile tırnaklanarak eklenir: `SET` parametre kabul etmez. **Diğer tüm değerler** parametrelidir (`$1`, `$2`, …). Kullanıcıdan SQL alınmaz; güvenlik gösterimindeki sorgular da sabittir.
- `denemeOlarak(kullanici, is)`: aynısı, ama işlem **her zaman** `ROLLBACK` ile biter. Yalnızca `/guvenlik-demo` kullanır.
- Procedure'lerin `RAISE NOTICE` mesajları (örn. "Bakım gerekli…") yakalanır ve bildirim olarak gösterilir.
- Hata eşlemesi `lib/hatalar.ts`: `42501` yetki, `23P01` tarih çakışması, `23514` kural (CHECK), `23505` tekrar, `22xxx` geçersiz değer, `P0002` bulunamadı, `55000` durum, `57014` zaman aşımı. Procedure'lerin Türkçe mesajları olduğu gibi gösterilir.

### Tasarım

- **Palet:** Kiremit / bej. Token'lar `app/globals.css` içindedir. Ana renk `#b4532a`, zemin `#f6efe6`, metin `#3a2a20`. Durum renkleri: başarı (zeytin), uyarı (hardal), hata (bordo), bilgi (petrol mavisi). Bütün metin/zemin çiftleri WCAG AA'yı sağlar (`node scripts/kontrast.mjs`).
- **Grafik paleti:** Şube renkleri ayrı ve doğrulanmış bir kategorik paletten gelir (`--chart-1` … `--chart-6`): renk körlüğü simülasyonunda ayırt edilebilirlik ve kontrast denetiminden geçti. Renk şubeye bağlıdır (`sube_id`), sıralamaya göre değişmez. Her grafikte lejant ve tablo görünümü vardır.
- **Yazı tipleri:** Başlıklar Fraunces (serif), gövde Plus Jakarta Sans, plaka ve SQL JetBrains Mono. Hepsi `next/font` ile, `latin-ext` alt kümesiyle (Türkçe karakterler) yüklenir.
- **Durumlar:** Her sayfada yükleniyor (iskelet), boş, hata ve yetki yok ekranları vardır.
- **Erişilebilirlik:** Klavye ile kullanım, görünür odak halkası, `aria-sort`, `aria-current`, ekran okuyucu metinleri.
- **Mobil:** Kenar menü 1024 px altında çekmeceye dönüşür. Tablolar kendi kaplarında kayar; sayfa yatay taşmaz (390 px'te denendi).

## Bilinen sınırlamalar

- **Sihirbazdaki araç listesi** bugün müsait olan araçlardan (`v_musait_araclar`) gelir. Şu an kirada olan bir aracı ileri bir tarih için ayırmak sihirbazdan yapılamaz.
- **Erken iade:** Erken iade edilen bir kiralama, planlanan `[başlangıç, bitiş)` aralığını korur (Kural 1 tamamlanmış kiralamaları da sayar). Bu yüzden araç bitiş tarihine kadar müsait listesinde görünmez.
- **Son rapor yenileme zamanı:** PostgreSQL materialized view'ın yenilenme zamanını kaydetmez. Zamanı uygulama bellekte tutar; sunucu yeniden başlatılınca bilgi sıfırlanır (sayfada belirtilir).
- **Güvenlik gösterimi:** `/guvenlik-demo` sabit sorguları diğer demo kullanıcıların rolleriyle de çalıştırır; örneğin A bölümü yonetici1 ile maskesiz 5 müşteri gösterir. Bu sayfa ders sunumu içindir; gerçek bir sistemde bulunmamalıdır.
- **Kimlik:** `app_kullanici` demo kullanıcıların (29 personel) hepsine geçebilir. Kimin adına çalışılacağına imzalı çerez karar verir, veritabanı ise o kullanıcının yetkilerini zorlar. Ayrıntı: `docs/yetkilendirme.md` bölüm 6.

## Teknoloji

Next.js 16.5 (App Router, Turbopack; `cacheComponents` kapalı, çünkü veri role bağlıdır ve önbelleğe alınmamalıdır), React 19, TypeScript strict, Tailwind CSS 4, shadcn/ui, `pg` 8 (ORM yok), zod 4, react-hook-form, TanStack Table 8, Recharts 3, sonner, date-fns (tr), lucide-react.
