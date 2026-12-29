# Sunum Notları — 10 dakika

Ana mesaj: **Kurallar veritabanında korunur; ön yüz yalnızca bunu gösterir.** Her demo adımında "bunu reddeden ön yüz değil, veritabanı" cümlesine geri dönülür.

## Demo öncesi kontrol listesi (sunumdan 15 dk önce)

1. **Docker Desktop açık mı?** `docker compose up -d` → `docker compose ps` çıktısında `arac_kiralama_db` "running".
2. **Veritabanını sıfırla:** `.\kur.ps1` (~30 sn). Böylece tarihler bugüne göre üretilir, önceki provalardaki kiralamalar silinir.
3. **Hızlı doğrulama (isteğe bağlı, ~20 sn):** `./tests/yetki_testleri.sh` → "55 / 55 OK".
4. **Uygulamayı başlat:** `cd app` → `npm run build` → `npm run start` (production; ilk açılış hızlı). Yedek: `npm run dev`.
5. **Tarayıcı:** `http://localhost:3000`, yakınlaştırma %110–125 (projeksiyon için). İki sekme açık olsun (çakışma demosu için).
6. **Hazır sekmeler / dosyalar:**
   - `docs/er_diyagrami.md` (Mermaid önizlemesi) ya da dbdiagram.io'da `er_diyagrami.dbml`
   - `docs/performans.md` bölüm 2 ve 3.1
   - Yedek: `docs/ekran_goruntuleri/` (internet/Docker sorununda görüntülerden anlatılır)
7. **Araç ve kiralama numaraları** her kurulumda aynı veriyi verir (belirlenimli), ama tarihler kurulum gününe göredir. Demo aracını kurulumdan sonra sihirbazda seçin; numarayı ezbere söylemeyin.

**Giriş yapılacak kullanıcılar:**

| Adım | Kullanıcı | Neden |
|---|---|---|
| Canlı akış | `personel_ist` (Hasan Kara, İstanbul Kadıköy) | Kiralama, iade, RLS |
| Güvenlik gösterimi | Herhangi biri (sayfa diğer kullanıcılarla da çalıştırır) | Maskeleme, RLS farkı, yetki reddi |
| Yedek | `yonetici1`, `muhasebe1` | Yönetici paneli; muhasebe yetki ekranı |

## Akış

| Süre | Bölüm |
|---|---|
| 0:00–1:00 | Tanıtım ve ER |
| 1:00–5:00 | Canlı akış: arama → kiralama → çakışma → iade ve ceza |
| 5:00–7:30 | `/guvenlik-demo` |
| 7:30–9:00 | Performans |
| 9:00–10:00 | Kapanış, sorular |

### 0:00–1:00 · Tanıtım ve ER

- "Çok şubeli bir araç kiralama işletmesi. 9 tablo; 3NF, hatta BCNF."
- ER'de göster: `kiralama` merkezde; müşteri ↔ araç çoka çok ilişkisini çözen ve kendi nitelikleri olan bir varlık.
- Tek bilinçli sapma: `kiralama.gunluk_ucret` tarihsel fiyat. "Araca zam gelince geçmiş sözleşmenin tutarı değişmemeli."
- Sayılar: 53 kısıt (5 tür), 8 view + 1 MV, 3 procedure, 9 fonksiyon, 29 index, 7 RLS politikası; ~50.000 kiralamalık test verisi.

### 1:00–5:00 · Canlı akış (`personel_ist`)

1. **Giriş:** `personel_ist` kartı. Sol alttaki "Bağlantı: app_kullanici → SET LOCAL ROLE personel_ist" satırını göster. "Uygulama tek rolle bağlanıyor ama her sorguyu bu kullanıcının rolüyle çalıştırıyor."
2. **Panel:** Yalnızca İstanbul Kadıköy sayıları. "Filtreyi ben yazmadım; RLS."
3. **Müsait araçlar:** Segment ve tarih filtresi; 7+ gün seçip indirimi göster (`fn_indirim_orani`). Bir araçta "Kirala".
4. **Sihirbaz:** Tarih adımında müsaitlik ve ücret anında gelir (`fn_arac_musait_mi`, `fn_kiralama_ucreti`). Müşteri adımında TC ve telefon maskeli (`v_musteri_maskeli`). Onayla → `CALL sp_kiralama_olustur`. Bildirimde kiralama numarası.
5. **Çakışma (EXCLUDE):** İkinci sekmede aynı aracı aynı tarihlere kiralamaya başla, iki sekmede de özet adımına kadar gel. İlk sekmede onayla, sonra ikincide onayla → **"… plakalı araç seçilen tarihlerde dolu"** (`23P01`).
   - Anlat: "Ön yüz araca müsait dedi, çünkü ekran açıldığında müsaitti. Veritabanı yazma anında yeniden kontrol etti. Procedure satırı `FOR UPDATE` ile kilitliyor; en son savunma hattı EXCLUDE kısıtı."
6. **İade ve gecikme cezası:** "Geciken iadeler" sayfası → bir kiralamada "İade al". Önizlemede gecikme günü × tarihsel günlük ücret × 1,5 (`fn_gecikme_cezasi`). km'yi girip onayla → `CALL sp_arac_iade`.
   - Bakım eşiği dolarsa "Bakım gerekli" bildirimi çıkar (procedure'ün `RAISE NOTICE`'i; Kural 9).
   - İsteğe bağlı: km'yi başlangıçtan küçük gir → reddedilir (Kural 8).

### 5:00–7:30 · `/guvenlik-demo`

- **A — Maskeleme:** Aynı sorgu iki rolle: `yonetici1` ham `musteri`, `personel_ist` `v_musteri_maskeli`. "Personelin `musteri` tablosunda hiç yetkisi yok; tek kapı bu view."
- **B — RLS:** `personel_ist` ve `personel_ank` aynı `SELECT … FROM v_aktif_kiralamalar` → farklı şube, farklı sayı. `fn_aktif_kullanici_sube_id()` sonucu ekranda.
- **C — permission denied:** `personel_ist` ile `SELECT * FROM musteri` ve `INSERT INTO kiralama` → gerçek PostgreSQL mesajı `42501`. Kullanıcıyı `yonetici1` yapınca izin verilir; INSERT yine geri alınır (sayfa her zaman ROLLBACK).
- Ek (zaman kalırsa): `muhasebe1` ile `/musteriler` adresini elle yaz → yetki ekranı. "Menüde gizlemek güvenlik değil; asıl engel veritabanı."

### 7:30–9:00 · Performans

`docs/performans.md` bölüm 2'deki tablo:

| Sorgu | Önce | Sonra | |
|---|---:|---:|---|
| Müşterinin kiralama geçmişi | 90,5 ms | 0,32 ms | **281×**, FK index'leri |
| Plakaya göre kiralamalar | 7,6 ms | 0,47 ms | **16×**, composite |
| Son 30 gün ödemeler | 11,1 ms | 0,85 ms | **13×** |
| Aylık gelir: view → MV | 93,7 ms | 0,09 ms | **~1.000×** |

- Bölüm 3.1'deki planı göster: önce `odeme` 23 kez baştan sona taranıyor (`loops=23`, `Rows Removed by Filter: 66892`), sonra `Index Scan using ix_odeme_kiralama_id`. "PostgreSQL FK'ye otomatik index açmaz."
- Dürüst kısım: (a) sorgusunda fark yok, çünkü 200 araç = 2 sayfa ve Seq Scan doğru seçim. (d)'de partial index çalışıyor ama süre maskeli view'da: güvenlik tercih edildi.
- Yazma maliyeti: toplu eklemede %25–100; sistem okuma ağırlıklı.

### 9:00–10:00 · Kapanış

"On isterin hepsi katalogdan doğrulandı (`docs/kontrol_listesi.md`). Test sonuçları: procedure 32/32, yetki 55/55. Bilinen sınırlamalar ve geliştirmeler raporun 11. bölümünde."

## Olası sorular ve kısa cevaplar

1. **Neden EXCLUDE, uygulamada ya da trigger'da kontrol değil?**
   "Önce kontrol et, sonra yaz" yaklaşımı eşzamanlı iki işlemde ikisini de geçirir (yarış durumu). EXCLUDE, GiST index üzerinden atomik olarak çalışır; iki işlemden biri mutlaka reddedilir. CHECK tek satıra bakar, UNIQUE yalnızca eşitlik bilir; aralık kesişimini (`&&`) yalnızca EXCLUDE ifade eder. Procedure'deki kontrol yalnızca anlaşılır bir mesaj için var.

2. **Neden SECURITY DEFINER?**
   Kullanıcıların tablolara yazma yetkisi yok. INVOKER olsaydı procedure'ü çalıştırabilmeleri için `kiralama`'da INSERT yetkisi gerekirdi; o yetkiyle procedure'ü atlayıp doğrudan yazabilirlerdi. DEFINER ile tek yazma yolu procedure'ün kontrollerinden geçer. Riskler: `search_path` sabitlendi, EXECUTE PUBLIC'ten alındı, dinamik SQL yok.

3. **DEFINER içinde `current_user` sahibi gösteriyorsa işlemi yapan kişiyi nasıl buluyorsunuz?**
   `COALESCE(NULLIF(current_setting('role'),'none'), session_user)`. İlk sürüm `session_user` kullanıyordu; ön yüz `app_kullanici` ile bağlanıp `SET ROLE` yaptığında hep `app_kullanici` görünüyordu. Düzelttik. Kullanıcı adını parametre almadık, çünkü herkes başka birinin adını verebilirdi; `SET ROLE` ise yalnızca üyesi olunan role yapılabilir, taklit edilemez.

4. **Maskeleme neden view ile, ön yüzde değil?**
   Ön yüzde maskelenseydi ham veri veritabanından çıkmış olurdu; psql ile bağlanan personel her şeyi görürdü. Personelin `musteri` tablosunda yetkisi yok, tek kapı maskeli view. `security_barrier`, kullanıcının WHERE koşulundaki bir fonksiyonun ham satırları görmesini engeller.

5. **3NF'den neden sapıldı?**
   `gunluk_ucret` aslında sapma değil: `arac_id → gunluk_ucret` geçerli değil, aynı araç farklı fiyatlarla kiralanıyor; bu sözleşmenin tarihsel fiyatı. `toplam_ucret`, `ceza_tutari` ise kontrollü türetilmiş alanlar: oranlar ileride değişse bile geçmiş sözleşme değişmemeli; yalnızca procedure yazdığı için tutarsızlaşamazlar; raporlar her seferinde yeniden hesaplamaz.

6. **`security_invoker` ne işe yarıyor?**
   Normal view sahibinin yetkisiyle çalışır; sahip süper kullanıcı olduğu için RLS atlanır. Şube bazlı 4 view'da `security_invoker = true`: sorgulayan kullanıcının yetkisi ve RLS uygulanır. Maskeli view'lar bilerek sahibinin yetkisiyle çalışır, çünkü kullanıcının alttaki tabloda yetkisi yoktur.

7. **Neden `INHERIT FALSE, SET TRUE`?**
   `app_kullanici` demo kullanıcılara geçebilir (`SET TRUE`) ama onların yetkilerini kendiliğinden taşımaz (`INHERIT FALSE`). Aksi halde uygulama rolü, rol değiştirmeden yöneticinin bütün yetkilerine sahip olurdu. `SET LOCAL` rolü transaction bitince geri alır; havuzdaki bağlantı başka isteğe yanlış rolle geçmez.

8. **Rol adı SQL'e nasıl ekleniyor, SQL injection riski yok mu?**
   `SET` parametre kabul etmez. Rol adı sabit bir beyaz listeden (29 personel hesabı) gelir ve yine de `escapeIdentifier` ile tırnaklanır. Diğer bütün değerler `$1, $2` parametreleriyle gider; kullanıcıdan SQL alınmaz.

9. **Materialized view bayatlarsa ne olur?**
   Rapor geçmiş ayları gösterir; gece yenileme yeterli. `REFRESH … CONCURRENTLY` okumaları engellemez (MV'de UNIQUE index gerekir). Güncel rakam gerekirse aynı tanımlı normal view var; testler ikisinin aynı sonucu verdiğini doğruluyor. Her iadede trigger ile yenilemek önerilmez: her iade ~90 ms'lik tam hesaplama başlatır.

10. **Kural 2 (yaş, ehliyet) neden CHECK değil?**
    CHECK zamandan bağımsız olmalı; `current_date` ile yazılan bir CHECK dün geçerli olan satırı bugün geçersiz sayar ve PostgreSQL bunu yeniden denetlemez. Kontrol, kiralama başlangıç gününe göre procedure'de. Zamandan bağımsız kısım (ehliyet doğumdan en az 18 yıl sonra) CHECK.

11. **Index'ler neden her sorguyu hızlandırmadı?**
    Küçük tablolarda (200 araç) Seq Scan daha ucuz; tüm tabloyu toplayan raporda index fayda vermez (çözüm MV). Ölçümü gizlemedik; `performans.md` bölüm 4'te gerekçeleriyle var.

## Yedek planlar

- **Çakışma hatası çıkmazsa:** İki sekmede *aynı* araç ve *kesişen* tarih seçildiğinden emin ol. Alternatif: zaten kirada olan bir aracın aktif kiralaması `/kiralamalar`'da görünür; o tarihleri sihirbazda seç → tarih adımında "dolu" uyarısı.
- **Geciken iade yoksa:** Kurulum bugüne göre ~20 gecikmiş kiralama üretir; yoksa `.\kur.ps1` yeniden çalıştırılmamış olabilir.
- **Docker açılmazsa:** Raporun 9. ve 10. bölümlerindeki ekran görüntüleriyle anlat.
- **Bir kiralamayı geri almak gerekirse:** `/kiralamalar` → "İptal" (yalnızca başlamamış kiralamalar), ya da sunumdan sonra `.\kur.ps1`.
