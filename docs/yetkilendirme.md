# Yetkilendirme, Maskeleme ve Row-Level Security

Ders isteri 9. Kaynak: `sql/08_roller_yetkiler.sql` · Testler: `tests/yetki_testleri.sh` · Sonuçlar: `tests/sonuclar/yetki_ozet.md`, `tests/sonuclar/yetki_testleri.txt`

## 1. Roller

| Rol | Tür | Üyeler | Görevi |
|---|---|---|---|
| `rol_yonetici` | Grup (NOLOGIN) | `yonetici1` | Tüm yetkiler |
| `rol_sube_personeli` | Grup (NOLOGIN) | `personel_ist` (İstanbul, şube 1), `personel_ank` (Ankara, şube 2) | Kiralama, iade, iptal (procedure ile); yalnızca kendi şubesi; müşteriyi maskeli görür |
| `rol_muhasebe` | Grup (NOLOGIN) | `muhasebe1` | Ödeme ve gelir verisini okur |
| `app_kullanici` | Kullanıcı (LOGIN) | — | Ön yüzün bağlandığı rol |

- Yetkiler grup rollerine verilir. Kullanıcılar bu rollere üye olarak yetkileri devralır. Yeni bir personel eklemek için yalnızca `GRANT rol_sube_personeli TO yeni_kullanici` ve `personel.db_kullanici` kaydı yeterlidir.
- **Tekrar çalıştırılabilirlik:** Roller sunucu düzeyindedir; `kur.sh` şemayı silse de roller kalır. Bu yüzden roller `DO` bloğunda "yoksa oluştur" mantığıyla oluşturulur. Şifreler, rol özellikleri (`NOSUPERUSER` vb.) ve üyelikler her kurulumda yeniden verilir. 08 hem tam kurulumda hem tek başına arka arkaya çalıştırılarak denendi.
- **Şifreler:** `.env` dosyasındaki `DEMO_SIFRE` değerinden gelir. `kur.sh` ve `kur.ps1` bunu `psql -v demo_sifre=...` ile geçirir. Değer tanımlı değilse 08'deki `'gelistirme'` sabiti kullanılır; dosyada **sadece geliştirme için** olduğu açıkça yazılıdır.

## 2. En az yetki prensibi

PostgreSQL'de `PUBLIC` sunucudaki bütün rolleri temsil eder ve varsayılan olarak geniş yetkilere sahiptir. 08 önce bunları geri alır, sonra her role yalnızca gerekeni verir.

| Varsayılan (PUBLIC) | 08'deki karşılığı |
|---|---|
| Her rol veritabanına bağlanabilir ve geçici tablo açabilir | `REVOKE ALL ON DATABASE ... FROM PUBLIC`; `CONNECT` yalnızca 4 role |
| `public` şemasını herkes kullanabilir | `REVOKE ALL ON SCHEMA public FROM PUBLIC`; `USAGE` yalnızca 4 role |
| Yeni fonksiyonları herkes çalıştırabilir | Projenin bütün fonksiyonlarında `REVOKE EXECUTE ... FROM PUBLIC` (eklenti fonksiyonları hariç) |
| Yeni procedure'leri herkes çalıştırabilir | 06'da `REVOKE EXECUTE ... FROM PUBLIC` |

## 3. Rol × nesne matrisi

**Gösterim:**
- **S** = SELECT
- **S(kolonlar)** = yalnızca belirtilen kolonlarda SELECT
- **ALL** = tüm yetkiler
- **X** = EXECUTE
- **—** = yetki yok
- **RLS** = satırlar politikayla süzülür

### Tablolar

| Nesne | rol_yonetici | rol_sube_personeli | rol_muhasebe | app_kullanici |
|---|---|---|---|---|
| `musteri` | ALL | **—** | **—** | **—** |
| `kiralama` | ALL (RLS: tümü) | S (RLS: kendi şubesi) | S(kiralama_id, toplam_ucret, ceza_tutari, durum, baslangic, bitis) (RLS: tümü) | S (RLS: tümü) |
| `arac` | ALL (RLS: tümü) | S (RLS: kendi şubesi) | — | S (RLS: tümü) |
| `odeme` | ALL | — | S | — |
| `personel` | ALL | S(personel_id, sube_id, ad, soyad) | — | S(personel_id, sube_id, ad, soyad) |
| `model`, `marka`, `sube` | ALL | S | — | S |
| `bakim` | ALL | S | — | S |

### View'lar ve materialized view

| Nesne | rol_yonetici | rol_sube_personeli | rol_muhasebe | app_kullanici |
|---|---|---|---|---|
| `v_musteri_maskeli` | S | S | — | S |
| `v_musait_araclar`, `v_aktif_kiralamalar`, `v_geciken_iadeler`, `v_bakimi_yaklasan_araclar` | S | S (RLS üzerinden kendi şubesi) | — | S |
| `v_musteri_kiralama_gecmisi` | S | — | — | S |
| `v_odeme_ozeti`, `v_sube_aylik_gelir` | S | — | S | S |
| `mv_sube_aylik_gelir` | ALL (REFRESH dahil) | — | S | S |

### Procedure'ler ve fonksiyonlar

| Nesne | rol_yonetici | rol_sube_personeli | rol_muhasebe | app_kullanici |
|---|---|---|---|---|
| `sp_kiralama_olustur`, `sp_arac_iade`, `sp_kiralama_iptal` | X | X | — | X |
| `fn_maskele_tc/telefon/email` | X | X | — | X |
| `fn_arac_musait_mi`, `fn_kiralama_ucreti`, `fn_indirim_orani`, `fn_gecikme_cezasi` | X | X | — | X |
| `fn_aktif_kullanici_sube_id` | X | X | — | — |
| `fn_oturum_personeli` | X | — | — | — |

### Neden bazı tablolarda SELECT var?

Şube personeline ve uygulamaya `kiralama`, `arac`, `bakim` ve `personel` üzerinde okuma yetkisi verilmesinin nedeni `security_invoker` view'lardır (bölüm 5). Böyle bir view, temel tabloları sorgulayan kullanıcının yetkisiyle okur. Bu tablolardaki satırlar RLS ile süzülür. `personel` tablosunda yalnızca kimlik, şube, ad ve soyad kolonları açıktır; `db_kullanici`, `rol` ve işe giriş tarihi şube personeline görünmez. `app_kullanici` ayrıca `db_kullanici`'yı okuyabilir: ön yüz, giriş yapan demo kullanıcının personel kaydını (sp_kiralama_olustur'a verilecek `personel_id`) bu eşleşmeyle bulur. app_kullanici zaten demo kullanıcılara geçebildiği için bu ona yeni bir bilgi açmaz; procedure verilen kimliği ayrıca doğrular. **`musteri` tablosunda hiçbir role yetki yoktur** (yönetici hariç).

**Yazma:**
- Yönetici dışında hiçbir rolün herhangi bir tabloya INSERT/UPDATE/DELETE yetkisi yoktur.
- Bütün yazma işlemleri SECURITY DEFINER procedure'lerle yapılır (06). Kurallar (Kural 2, 3, 7, 8, 10) bu sayede atlatılamaz.

**Fonksiyon yetkileri:**
- Bir view'ın içinde çağrılan fonksiyon, view'ı sorgulayan kullanıcı tarafından çağrılmış sayılır. View sahibinin yetkisiyle çalışan `v_musteri_maskeli` için de durum aynıdır. Bu yüzden maskeli kolonları okuyan rollere `fn_maskele_*` verilir.
- Kontrol yalnızca planda gerçekten çalışan fonksiyonlar için yapılır. `v_odeme_ozeti` maskeli view'dan yalnızca ad ve soyadı aldığı için muhasebeye `fn_maskele_*` yetkisi gerekmez ve verilmez. Bu davranış testle doğrulandı.

## 4. Maskeleme yaklaşımı

### Uygulanan: view + fonksiyon

- `fn_maskele_tc`, `fn_maskele_telefon` ve `fn_maskele_email` (04) maskeleme kuralını tek bir yerde tanımlar. IMMUTABLE ve STRICT'tir, ayrıca test edilmiştir.
- `v_musteri_maskeli` (05) ham kimlik kolonlarını hiç içermez:
  - TC, telefon ve e-posta maskelenir.
  - Ehliyet no `***` olarak gösterilir.
  - Doğum tarihi yerine yaş verilir.
- View **sahibinin yetkisiyle** çalışır (security_invoker kapalı). Kullanıcı ham tabloya yetkisi olmadan maskeli sonucu görür.
- View `security_barrier`'dır. Kullanıcının eklediği koşullar maskelenmemiş değerleri sızdıramaz.
- Personelin kiraladığı müşteri bilgisi gereken diğer view'lar (`v_aktif_kiralamalar`, `v_geciken_iadeler`, `v_odeme_ozeti`) müşteriyi ham tablodan değil bu view'dan alır. Bu sayede invoker olsalar bile `musteri` tablosunda yetki gerektirmezler.

Test çıktısı (`personel_ist`):

```
musteri_id | tc_no_maskeli | telefon_maskeli | email_maskeli     | ehliyet_no
1          | 394******22   | 0535 *** 57 45  | f***1@example.com | ***
```

Aynı müşteri `yonetici1` için: `39482092722 | 0535 989 57 45 | fatma.simsek1@example.com`.

### Neden bu yol?

PostgreSQL'de **yerleşik dinamik veri maskeleme yoktur**. SQL Server'daki "Dynamic Data Masking" ya da Oracle'daki "Data Redaction" gibi, aynı kolonu role göre farklı gösteren bir özellik bulunmaz. PostgreSQL'deki standart karşılığı:

- **Kolon bazlı yetki:** Bir kolonu tamamen gizler ama maskeli halini veremez. Bu projede muhasebenin `kiralama` erişiminde kullanıldı.
- **View + fonksiyon:** Maskeli bir "sunum katmanı" sağlar, ham tabloya erişim kapatılır. Bu projede uygulanan yol budur.

### Alternatif: PostgreSQL Anonymizer (`anon` eklentisi)

- Kolonlara `SECURITY LABEL FOR anon ON COLUMN musteri.tc_no IS 'MASKED WITH FUNCTION anon.partial(...)'` gibi maskeleme kuralları yazılır.
- "Maskeli" olarak işaretlenen bir rol aynı tabloyu sorguladığında veriyi otomatik maskeli görür (dinamik maskeleme).
- Ayrıca statik anonimleştirme ve maskeli döküm (dump) gibi özellikler sunar.
- **Kullanılmama nedeni:** Resmi PostgreSQL Docker imajında bulunmayan ayrı bir eklentidir ve kurulum gerektirir. Ders isteri ise standart PostgreSQL araçlarıyla (rol, GRANT, view, fonksiyon, RLS) gösterilmek istendi.

### Bilinen maliyet

`security_barrier` view dış sorguyla birleştirilemez. Bu yüzden `v_geciken_iadeler` 21 satır için 10.000 müşterinin tamamını maskeler (~35 ms). Ölçüm ve çözüm seçenekleri `docs/performans.md` bölüm 4.2'de.

## 5. Row-Level Security

`kiralama` ve `arac` tablolarında RLS etkindir. RLS etkin bir tabloda kendisine uyan politika bulunmayan rol **hiçbir satırı göremez** (varsayılan ret). Bu yüzden tabloyu okuyan her rol için bir politika vardır.

| Politika | Tablo | Komut | Rol | Koşul |
|---|---|---|---|---|
| `pol_arac_sube_personeli` | arac | SELECT | rol_sube_personeli | `sube_id = fn_aktif_kullanici_sube_id()` |
| `pol_kiralama_sube_personeli` | kiralama | SELECT | rol_sube_personeli | `arac_id IN (SELECT arac_id FROM arac WHERE sube_id = fn_aktif_kullanici_sube_id())` |
| `pol_arac_yonetici`, `pol_kiralama_yonetici` | arac, kiralama | ALL | rol_yonetici | `true` (okuma ve yazma) |
| `pol_kiralama_muhasebe` | kiralama | SELECT | rol_muhasebe | `true` (kolonlar GRANT ile sınırlı) |
| `pol_arac_uygulama`, `pol_kiralama_uygulama` | arac, kiralama | SELECT | app_kullanici | `true` |

- Kiralamanın şubesi, aracın şubesidir.
- `IN (alt sorgu)` biçimi, şubenin araçlarının bir kez bulunmasını (hashed SubPlan) ve her kiralama satırında yalnızca `arac_id`'ye bakılmasını sağlar.

### `fn_aktif_kullanici_sube_id()`

```sql
CREATE FUNCTION fn_aktif_kullanici_sube_id() RETURNS INTEGER
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp
AS $$
    SELECT p.sube_id FROM personel p
    WHERE p.db_kullanici = COALESCE(NULLIF(current_setting('role'), 'none'), session_user::text);
$$;
```

- **SECURITY DEFINER:** Şube personelinin `personel.sube_id` ve `db_kullanici` kolonlarına yetkisi yoktur. Fonksiyon bunları sahibin yetkisiyle okur ve yalnızca tek bir sayı döndürür.
- **STABLE:** Sonuç sorgu içinde değişmez.
- **`SET search_path`:** search_path saldırısına karşı (06'daki gerekçe).
- **İçeride neden `current_user` yok:** SECURITY DEFINER bir fonksiyonun içinde `current_user` fonksiyonun **sahibidir** (postgres), çağıran kullanıcı değildir. `current_user` ile eşleşme hiç bulunamazdı.
- **İşlemi yapan kullanıcı nasıl bulunur:** Oturumda `SET ROLE` yapılmışsa o rol (`current_setting('role')`), yapılmamışsa oturumu açan kullanıcı (`session_user`). Demo kullanıcı psql'den kendi adıyla bağlanınca `session_user` kullanılır. Ön yüz `app_kullanici` ile bağlanıp `SET LOCAL ROLE personel_ist` yapınca o rol kullanılır (bkz. bölüm 6). `role` ayarı SECURITY DEFINER içinde değişmez ve **taklit edilemez**: PostgreSQL `SET ROLE`'e (ve `set_config('role', …)`'a) yalnızca oturum kullanıcısının geçebileceği roller için izin verir. Test: `personel_ist` → `SET ROLE personel_ank` reddedilir.
- **Neden parametre almıyor:** `fn_aktif_kullanici_sube_id(current_user)` biçimi politikada da doğru çalışırdı. Ama fonksiyonu çağırabilen herkes istediği kullanıcının şubesini sorgulayabilirdi. Ayrıca SECURITY DEFINER procedure'ler kullanıcıyı bu yolla alamaz, çünkü içlerinde `current_user` sahiptir. 04'teki `fn_oturum_personeli()` aynı kuralı kullanır; tek kural iki yerde geçerlidir.
- Kullanıcı bir personel değilse fonksiyon NULL döner ve politika hiçbir satır göstermez. Hata güvenli tarafta kalır.

### View'lar ve RLS: `security_invoker`

View'lar varsayılan olarak **sahibinin** yetkisiyle çalışır. Tüm nesnelerin sahibi süper kullanıcı (postgres) olduğundan böyle bir view RLS'i **atlar**. Test betiği bunu gösteriyor: `v_aktif_kiralamalar` için `security_invoker` geçici olarak kapatıldığında `personel_ist` **1,2,3,4,5,6** şubelerinin kiralamalarını görüyor. Açıkken yalnızca **1**'i görüyor.

| View | security_invoker | Gerekçe |
|---|---|---|
| `v_musait_araclar`, `v_aktif_kiralamalar`, `v_geciken_iadeler`, `v_bakimi_yaklasan_araclar` | **true** | Şube bazlı süzülmeleri gerekir; RLS sorgulayan kullanıcıya göre uygulanır |
| `v_musteri_maskeli` | false (+ security_barrier) | Maskeleme sınırıdır; invoker olsaydı kullanıcıya `musteri` tablosunda yetki gerekirdi. Müşteriler şubeye bağlı değildir |
| `v_musteri_kiralama_gecmisi` | false (+ security_barrier) | Yalnızca yönetici ve uygulama kullanır (ikisi de tüm şubeler) |
| `v_odeme_ozeti`, `v_sube_aylik_gelir` | false | Yalnızca yönetici, muhasebe ve uygulama kullanır; şube personeline verilmez |
| `mv_sube_aylik_gelir` | (seçenek yok) | Veri REFRESH anında sahibin yetkisiyle hesaplanır; şube personeline verilmez |

Kural: **Şube personeline açılan ve şubeye bağlı veri içeren her view `security_invoker = true` olmalıdır.** Sahibinin yetkisiyle çalışan view'lar yalnızca tüm şubeleri görmeye yetkili rollere açılır.

### SECURITY DEFINER procedure'ler ve RLS

06'daki procedure'ler sahibin (süper kullanıcı) yetkisiyle çalışır, bu yüzden **RLS'i atlar**. Şube kontrolü bu nedenle procedure'lerin içinde açıkça yapılır (`fn_oturum_personeli()` ile, Kural 7). Test kanıtı:

- `personel_ist` Ankara'nın 49339 numaralı kiralamasını RLS yüzünden **göremiyor** (`count = 0`).
- Aynı kiralamayı `sp_arac_iade` ile iade etmeye çalıştığında procedure kaydı **bulabiliyor** (RLS atlandı), ama kendi kontrolü reddediyor: *"Kiralama #49339 başka bir şubeye ait; yalnızca kendi şubenizin kiralamalarında işlem yapabilirsiniz."*
- Ankara aracını kiralama ve başka bir personel adına kiralama denemeleri de procedure içinde reddediliyor.
- `yonetici1` aynı iadeyi yapabiliyor.

## 6. Ön yüz: `app_kullanici` + `SET LOCAL ROLE`

Ön yüz veritabanına her zaman tek bir kullanıcıyla (`app_kullanici`) bağlanır. Giriş yapan demo kullanıcının yetkileri **her işlemde** veritabanında uygulanır:

```sql
BEGIN;
SET LOCAL ROLE personel_ist;   -- rol adı ön yüzde sabit beyaz listeden gelir
SELECT … FROM v_aktif_kiralamalar;   -- yetki, maskeleme ve RLS personel_ist'e göre
COMMIT;                        -- SET LOCAL işlem bitince kendiliğinden geri alınır
```

Bunun için 08'de:

```sql
GRANT yonetici1, personel_ist, personel_ank, muhasebe1 TO app_kullanici
    WITH INHERIT FALSE, SET TRUE;
```

- **`SET TRUE`:** `app_kullanici` bu kullanıcılara `SET ROLE` ile geçebilir. Başka bir role (örn. `postgres`) geçemez; bu da test edildi.
- **`INHERIT FALSE`:** Bu en önemli ayrıntıdır. Düz `GRANT yonetici1 TO app_kullanici` yazılsaydı üyelik varsayılan olarak yetkileri miras alırdı. O durumda `app_kullanici`, `SET ROLE` yapmadan da `rol_yonetici`'nin bütün yetkilerine (tüm tablolara yazma, `musteri` ham veri) sahip olurdu. Yetkiler miras alınmadığı için `app_kullanici` kendi adına hâlâ hiçbir tabloya yazamaz. RLS politikalarındaki `TO rol_…` eşleşmesi de miras alınan yetkiye bakar.
- **Kimlik:** `session_user` her zaman `app_kullanici`'dir. RLS (`fn_aktif_kullanici_sube_id`) ve procedure'ler (`fn_oturum_personeli`) işlemi yapan kullanıcıyı `SET ROLE` değerinden bulur (bölüm 5). Bu düzeltme yapılmadan önce procedure'ler ön yüzden gelen çağrıda personeli bulamıyor ve şube kontrolünü atlıyordu: `personel_ist` ön yüzden Ankara'nın kiralamasını iade alabilirdi. Testlerde `→personel_ist: Ankara kiralamasını iade` satırı bunu doğrular.
- **Güven sınırı:** `app_kullanici` dört demo kullanıcının hepsine geçebilir. Yani kimin adına çalışılacağına ön yüzün oturum yönetimi (imzalı cookie) karar verir. Veritabanı, seçilen kullanıcının yetkilerini zorlar. Üretimde her personel kendi veritabanı kullanıcısıyla bağlanabilir ya da kimlik bir kimlik sağlayıcıdan doğrulanır.

`app_kullanici` `SET ROLE` yapmadan sorgularsa (ön yüz bunu yapmaz) kendi yetkileriyle çalışır: view'ları okur, RLS ile tüm şubeleri görür, tablolara yazamaz, `musteri` ve `odeme`'ye erişemez.

## 7. Test sonuçları

`tests/yetki_testleri.sh` her kullanıcıyla **şifre ile** bağlanır. Docker modunda bağlantı container'ın ağ adresi üzerinden yapılır; orada `scram-sha-256` doğrulaması geçerlidir. Yanlış şifreyle bağlantının reddedildiği ayrıca elle denendi (betikte yok). Yazma denemeleri `BEGIN … ROLLBACK` içindedir.

**Sonuç: 55 / 55 OK.** (Ön yüz yolu, yani `app_kullanici` + `SET LOCAL ROLE`, için 13 test dahil.) Tam tablo `tests/sonuclar/yetki_ozet.md` dosyasında. Öne çıkanlar:

| Kullanıcı | Test | Beklenen | Gelen |
|---|---|---|---|
| personel_ist | `SELECT * FROM musteri` | RED | permission denied for table musteri |
| personel_ist | `v_musteri_maskeli` | İZİN | `394******22 \| 0535 *** 57 45 \| f***1@example.com \| ***` |
| personel_ist | `v_aktif_kiralamalar` | İZİN | subeler=1 kayit=36 |
| personel_ist | `kiralama` tablosu (RLS) | İZİN | subeler=1 kayit=15069 |
| personel_ist | Ankara aracını kiralama | RED | Personel yalnızca kendi şubesindeki araçları kiralayabilir … |
| personel_ist | Başka personel adına kiralama | RED | Başka bir personel adına kiralama oluşturamazsınız. |
| personel_ist | Kendi şubesinde kiralama (procedure) | İZİN | kiralama_id döndü |
| personel_ist | `kiralama`'ya doğrudan INSERT | RED | permission denied for table kiralama |
| personel_ank | **aynı** `v_aktif_kiralamalar` sorgusu | İZİN | subeler=2 kayit=22 |
| muhasebe1 | `odeme` | İZİN | odeme=66893 toplam=311543826.00 |
| muhasebe1 | `kiralama` izinli kolonlar | İZİN | kayit=50561 (tüm şubeler) |
| muhasebe1 | `SELECT musteri_id FROM kiralama` | RED | permission denied for table kiralama |
| muhasebe1 | `SELECT * FROM musteri` | RED | permission denied for table musteri |
| yonetici1 | `SELECT tc_no FROM musteri` | İZİN | 39482092722 (ham) |
| yonetici1 | `v_aktif_kiralamalar` | İZİN | subeler=1,2,3,4,5,6 kayit=120 |
| yonetici1 | `REFRESH MATERIALIZED VIEW CONCURRENTLY` | İZİN | PostgreSQL 17 `MAINTAIN` yetkisiyle, sahip olmadan |
| app_kullanici | `INSERT INTO kiralama` / `UPDATE arac` / `DELETE FROM odeme` | RED | permission denied |
| app_kullanici | `CALL sp_kiralama_olustur(...)` | İZİN | kiralama_id döndü |

## 8. Bilinen sınırlamalar ve üretim için öneriler

- **Nesne sahibi süper kullanıcı:** Kurulum postgres ile yapıldığı için view'lar, SECURITY DEFINER procedure'ler ve fonksiyonlar süper kullanıcı yetkisiyle çalışır. Üretimde nesneler süper kullanıcı olmayan ayrı bir sahip rolüne (ör. `arac_kiralama_sahip`) devredilmelidir. Böylece bir procedure'deki olası bir hata tüm sunucuyu etkilemez.
- **`bakim` tablosunda RLS yok:** Şube personeli tüm şubelerin bakım kayıtlarını doğrudan sorgulayabilir. `v_bakimi_yaklasan_araclar` ise araç RLS'i sayesinde yalnızca kendi şubesini gösterir. Bakım kayıtları kişisel veri içermediği için bu kabul edildi; gerekirse `kiralama`'dakine benzer bir politika eklenebilir.
- **Varsayılan yetkiler:** 08'den sonra oluşturulan yeni bir fonksiyon yine PUBLIC'e açık olur. Kalıcı bir sistemde `ALTER DEFAULT PRIVILEGES ... REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC` tanımlanmalıdır.
- **Şifreler:** Demo şifresi tüm kullanıcılar için aynıdır ve yalnızca geliştirme içindir.
