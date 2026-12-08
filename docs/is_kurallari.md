# İş Kuralları ve Veritabanında Korunma Biçimleri

Bu belgede sistemin iş kuralları ve her kuralın veritabanında hangi mekanizmayla korunacağı yer alır. Mekanizmalar dört türdür:

| Mekanizma | Ne zaman kullanılır |
|---|---|
| **Constraint** (CHECK, EXCLUDE, UNIQUE, FK) | Kural tek bir satırın kendi alanlarıyla ya da aynı tablodaki satırlar arasında, zamana bağlı olmadan ifade edilebiliyorsa. Hiçbir yoldan atlatılamaz. |
| **Fonksiyon** | Bir hesaplama birden çok yerde (procedure, view, rapor) aynı şekilde yapılacaksa. |
| **Procedure** | Kural başka tablolara bakmayı, o anki tarihi ya da o anki kullanıcıyı gerektiriyorsa ve birden fazla tabloya yazılıyorsa. |
| **RLS** (Row Level Security) | Kural kimin hangi satırları görebileceğini belirliyorsa. |

Belgede geçen nesne adlarının hepsi SQL'e yazılmıştır: kısıtlar (`02_kisitlar.sql`), fonksiyonlar (`04_fonksiyonlar.sql`), view'lar (`05_viewlar.sql`), procedure'ler (`06_procedurelar.sql`) ve RLS politikaları (`08_roller_yetkiler.sql`). Ayrıntılar: `procedureler.md`, `yetkilendirme.md`.

## Özet tablo

| # | Kural | Mekanizma | Nesne |
|---|---|---|---|
| 1 | Bir araç aynı tarih aralığında yalnızca bir aktif ya da tamamlanmış kiralamaya sahip olabilir. İptal edilenler hariç tutulur. | Constraint (EXCLUDE) + Fonksiyon | `ex_kiralama_arac_tarih_cakismasi`, `fn_arac_musait_mi` |
| 2 | Müşteri en az 21 yaşında olmalı ve ehliyeti en az 2 yıllık olmalı. | Procedure (+ destekleyici CHECK) | `sp_kiralama_olustur`, `chk_musteri_ehliyet_yasi` |
| 3 | Durumu `bakimda` veya `pasif` olan araç kiralanamaz. | Procedure + Fonksiyon | `sp_kiralama_olustur`, `fn_arac_musait_mi` |
| 4 | Kiralama süresi en az 1, en fazla 90 gündür. | Constraint (CHECK) | `chk_kiralama_sure` |
| 5 | 7 gün ve üzeri kiralamada %10, 30 gün ve üzeri kiralamada %20 indirim uygulanır. | Fonksiyon | `fn_indirim_orani`, `fn_kiralama_ucreti` |
| 6 | Geç iade cezası, geciken her gün için günlük ücretin %150'sidir. | Fonksiyon + Procedure | `fn_gecikme_cezasi`, `sp_arac_iade` |
| 7 | Personel yalnızca kendi şubesindeki araçları kiralayabilir ve yalnızca kendi şubesinin kiralamalarını görür. | Procedure + RLS | `sp_kiralama_olustur`, `sp_arac_iade`, `sp_kiralama_iptal`, `pol_arac_sube_personeli`, `pol_kiralama_sube_personeli` |
| 8 | İadede araç km'si azalamaz: `iade_km >= baslangic_km`. | Constraint (CHECK) + Procedure | `chk_kiralama_iade_km`, `sp_arac_iade` |
| 9 | Her 10.000 km'de bir bakım gerekir. | View + Procedure | `v_bakimi_yaklasan_araclar`, `sp_arac_iade` |
| 10 | Kiralama anındaki günlük ücret kiralama tablosuna kopyalanır. | Procedure (+ NOT NULL / CHECK) | `sp_kiralama_olustur`, `chk_kiralama_gunluk_ucret_pozitif` |

## Kuralların ayrıntıları

### Kural 1 — Tarih çakışması yasağı

- **Mekanizma:** Kısıt `EXCLUDE USING gist (arac_id WITH =, daterange(baslangic, bitis, '[)') WITH &&) WHERE (durum <> 'iptal')` biçimindedir. Aynı araç için iptal edilmemiş iki kiralamanın tarih aralıkları kesişemez.
- **Neden CHECK veya UNIQUE değil:** CHECK yalnızca tek bir satıra bakar. UNIQUE yalnızca eşitliği yakalar, aralıkların kesişmesini yakalayamaz. Satırlar arası aralık çakışmasını kısıt düzeyinde yalnızca EXCLUDE yakalayabilir.
- **Ayrıntılar:**
  - Aralık yarı açıktır (`[)`). Bu yüzden bir kiralamanın bitiş günü, bir sonraki kiralamanın başlangıç günü olabilir; araç sabah iade edilip aynı gün tekrar kiralanabilir.
  - `WHERE (durum <> 'iptal')` koşulu iptal edilen kiralamaları kontrol dışında bırakır.
  - `arac_id` tamsayısını gist indeksinde `=` ile karşılaştırmak için `btree_gist` eklentisi gerekir.
- **Sınırlama:** Kısıt planlanan tarihlere (`baslangic`, `bitis`) bakar. Geç iadede aracın gerçek kullanım süresi planlananı aşabilir. Bu boşluğu `fn_arac_musait_mi` kapatır: planlanan bitişi geçmiş ama iade edilmemiş aktif kiralaması olan aracı, teslim edilene kadar meşgul sayar. `sp_kiralama_olustur` bu fonksiyonu kullanır.
- **Önceden kontrol:** `fn_arac_musait_mi(p_arac_id, p_baslangic, p_bitis)` aynı çakışma koşulunu (`daterange && daterange`, iptaller hariç) ve Kural 3'ü (bakımda/pasif) sorgular. Böylece ön yüz, kiralama denemeden önce aracın müsait olup olmadığını sorabilir.

### Kural 2 — Yaş ve ehliyet süresi

- **Mekanizma:** `sp_kiralama_olustur`, kiralamanın başlangıç tarihine göre iki koşulu kontrol eder ve koşul sağlanmazsa hata verir:
  - `dogum_tarihi + 21 yıl <= baslangic`
  - `ehliyet_tarihi + 2 yıl <= baslangic`
- **Neden CHECK değil:** Yaş, "bugüne göre" hesaplanan bir değerdir. CHECK içinde `current_date` kullanılırsa sonuç zamana bağlı olur. Bugün geçersiz olan bir satır yarın geçerli hale gelebilir, ya da tam tersi olabilir. PostgreSQL CHECK ifadelerinin değişmez (immutable) olmasını bekler; zamana bağlı bir CHECK, yedekten geri yüklemede bile hata verebilir. Ayrıca kural musteri ve kiralama tablolarını birlikte gerektirir; CHECK ise yalnızca tek bir satıra bakabilir.
- **Destekleyici CHECK:** Musteri tablosunda zamana bağlı olmayan bir satır içi kontrol yapılabilir: `chk_musteri_ehliyet_yasi: ehliyet_tarihi >= dogum_tarihi + 18 yıl` (ehliyet 18 yaşından önce alınamaz). Bu kontrol hatalı veri girişini engeller, ancak Kural 2'nin yerini tutmaz.

### Kural 3 — Bakımdaki ya da pasif araç kiralanamaz

- **Mekanizma:** `sp_kiralama_olustur`, `fn_arac_musait_mi` ile kontrol eder. Aracın `durum` değeri `bakimda` veya `pasif` ise kiralamayı ayrı bir mesajla reddeder (SQLSTATE `55000`). `kirada` durumundaki araç, mevcut kiralamasıyla çakışmayan ileri bir tarih için kiralanabilir. Kiralama bugün başlıyorsa procedure aracın durumunu `kirada` yapar.
- **Neden procedure:** Kural, kiralama tablosuna yazarken başka bir tabloyu (`arac`) kontrol etmeyi gerektirir.
- **Atlatılamazlık:** `app_kullanici` ve `rol_sube_personeli` rollerinin `kiralama` tablosuna doğrudan INSERT yetkisi yoktur. Kiralama yalnızca procedure ile oluşturulabildiği için kontrol atlanamaz.

### Kural 4 — Süre 1–90 gün

- **Mekanizma:** `chk_kiralama_sure: (bitis - baslangic) BETWEEN 1 AND 90`.
- **Süre tanımı:** Süre `bitis - baslangic` gün olarak hesaplanır. 1 Mart'ta başlayıp 2 Mart'ta biten kiralama 1 günlüktür. Kural aynı satırdaki iki alana bağlıdır ve zamandan bağımsızdır, bu yüzden CHECK için uygundur.

### Kural 5 — Süreye bağlı indirim

- **Mekanizma:**
  - `fn_indirim_orani(p_gun)`: 30 gün ve üzeri için `0.20`, 7–29 gün için `0.10`, daha kısa süreler için `0` döndürür (IMMUTABLE).
  - `fn_kiralama_ucreti(p_arac_id, p_baslangic, p_bitis)` = `gun × aracın güncel gunluk_ucret'i × (1 − fn_indirim_orani(gun))` (STABLE). Geçersiz tarih, 90 günü aşan süre ya da olmayan araçta hata verir.
  - `sp_kiralama_olustur` sonucu `toplam_ucret` alanına yazar.
- **Örnek:** 10 gün × 1000 TL = 10.000 TL; %10 indirimle **9.000 TL**.
- **Neden fonksiyon:** Aynı hesaplama hem procedure'de hem fiyat teklifi gösteren view'larda ve ön yüzde kullanılacak. Tek bir yerde tanımlanırsa kural değiştiğinde tek yerin güncellenmesi yeterli olur.

### Kural 6 — Geç iade cezası

- **Mekanizma:**
  - `fn_gecikme_cezasi(p_kiralama_id, p_iade_tarihi)` = `max(p_iade_tarihi − bitis, 0) × kiralama.gunluk_ucret × 1.5` (STABLE). İptal edilmiş ya da olmayan kiralamada hata verir.
  - `sp_arac_iade` iade sırasında sonucu `ceza_tutari` alanına yazar.
  - `chk_kiralama_ceza_negatif_degil` kısıtı cezanın negatif olmasını engeller.
- **Örnek:** Günlüğü 1200 TL olan araç 2 gün geç iade edilirse ceza 2 × 1200 × 1,5 = **3.600 TL** olur.
- **Karar:** Erken iadede ücret iadesi yapılmaz. Ceza hesabında kiralamaya kopyalanan günlük ücret kullanılır (Kural 10), aracın güncel fiyatı kullanılmaz.

### Kural 7 — Personelin şube sınırı

- **Kimlik:** İşlemi yapan veritabanı kullanıcısının personel kaydı `personel.db_kullanici` eşleşmesiyle bulunur. İşlemi yapan kullanıcı, `SET ROLE` yapılmışsa o roldür (ön yüz böyle çalışır), yapılmamışsa `session_user`'dır. SECURITY DEFINER nesnelerin içinde `current_user` sahibi gösterdiği için kullanılmaz. Bu kural `fn_oturum_personeli()` ve `fn_aktif_kullanici_sube_id()` içinde uygulanır.
- **Yazma tarafı (procedure):** `sp_kiralama_olustur`, kiralamayı yapan personelin (`p_personel_id`) şubesi ile aracın şubesi aynı değilse kiralamayı reddeder. Oturumdaki kullanıcı `personel` rolündeyse yalnızca kendi adına işlem yapabilir. `sp_arac_iade` ve `sp_kiralama_iptal` de oturumdaki personelin şubesini kontrol eder; `yonetici` tüm şubelerde işlem yapabilir.
- **Okuma tarafı (RLS):**
  - `kiralama` ve `arac` tablolarında RLS etkinleştirilir.
  - `rol_sube_personeli` için tanımlanan politikalar (`pol_arac_sube_personeli`, `pol_kiralama_sube_personeli`), kullanıcının yalnızca kendi şubesindeki araçları ve bu araçlara ait kiralamaları görmesini sağlar. Şube `fn_aktif_kullanici_sube_id()` ile bulunur (SECURITY DEFINER; SET ROLE değeri, yoksa `session_user`).
  - Bu sayede `personel_ist` Ankara şubesinin kiralamalarını hiçbir sorguyla göremez.
- **Not:** RLS tablo sahibine ve süper kullanıcıya uygulanmaz. `SECURITY DEFINER` procedure'ler de tablo sahibinin yetkisiyle çalışır. Bu yüzden şube kontrolü procedure içinde ayrıca, açıkça yapılır.

### Kural 8 — İade km'si azalamaz

- **Mekanizma:**
  - `chk_kiralama_iade_km: iade_km IS NULL OR iade_km >= baslangic_km`. NULL değeri, aracın henüz iade edilmediğini gösterir.
  - `sp_arac_iade`, iade km'sini aracın `km` alanına da yazar. Böylece aracın km değeri de yalnızca artabilir.

### Kural 9 — 10.000 km'de bir bakım

- **Mekanizma:**
  - Ölçüt: aracın km'si ile son bakım km'si (bakım yoksa 0) arasındaki fark 10.000 veya daha fazlaysa bakım gerekir.
  - `v_bakimi_yaklasan_araclar`: Farkı 9.000 km'yi geçmiş araçları, bakıma kalan km ile listeler (`gecikmiş` / `yaklaşıyor`).
  - `sp_arac_iade`: İadede aynı ölçütü iade km'siyle hesaplar. Bakım gerekiyorsa aracın durumunu `musait` yerine `bakimda` yapar ve NOTICE verir. Böylece Kural 3 devreye girer ve araç bakımı yapılmadan yeniden kiralanamaz.
  - Planlanan `fn_bakim_gerekli_mi` fonksiyonu yazılmadı: ölçüt yalnızca bu iki yerde kullanıldığı için ayrı bir fonksiyona gerek görülmedi.
- **Neden constraint değil:** Kural, `arac` ve `bakim` tablolarındaki verinin toplamına (son bakım) bağlıdır. Bu yüzden tek satırlık bir CHECK ile ifade edilemez.

### Kural 10 — Tarihsel günlük ücret

- **Mekanizma:**
  - `sp_kiralama_olustur`, kiralama anında `arac.gunluk_ucret` değerini `kiralama.gunluk_ucret` alanına kopyalar.
  - Alan `NOT NULL` olarak tanımlanır.
  - `chk_kiralama_gunluk_ucret_pozitif` kısıtı ücretin pozitif olmasını sağlar.
- **Gerekçe:** Bu bilinçli bir tasarım kararıdır ve normalizasyon ihlali değildir; ayrıntılı açıklama `normalizasyon.md` dosyasının 6. bölümündedir. Kısaca: aracın fiyatı sonradan değişse bile geçmiş kiralamaların tutarı değişmez.

## Kurallara ek veri bütünlüğü kısıtları

Aşağıdaki kısıtlar bir iş kuralından doğrudan gelmez. Bozuk veri girişini engellerler ve Ders İsteri 4'e (en az 3 türde, en az 5 constraint) katkı sağlarlar.

| Kısıt | Tablo | İfade |
|---|---|---|
| `chk_arac_gunluk_ucret_pozitif` | arac | `gunluk_ucret > 0` |
| `chk_arac_km_negatif_degil` | arac | `km >= 0` |
| `chk_arac_durum`, `chk_kiralama_durum`, `chk_model_yakit_tipi` … | ilgili tablolar | Değer listeleri (`IN (...)`) |
| `chk_musteri_tc_no` | musteri | `tc_no ~ '^[1-9][0-9]{10}$'` |
| `chk_kiralama_iade_tarihi` | kiralama | `iade_tarihi IS NULL OR iade_tarihi >= baslangic` |
| `chk_kiralama_tamamlandi_iade` | kiralama | `durum = 'tamamlandi'` ise `iade_tarihi` ve `iade_km` dolu olmalı |
| `chk_odeme_tutar_pozitif` | odeme | `tutar > 0` |
| `chk_odeme_kart_son4` | odeme | Kredi kartında `kart_son4` dolu ve 4 rakam olmalı; diğer yöntemlerde NULL olmalı |
| `chk_bakim_maliyet_negatif_degil` | bakim | `maliyet >= 0` |
