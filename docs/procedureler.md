# Stored Procedure'ler

Kaynak: `sql/06_procedurelar.sql` · Testler: `tests/procedure_testleri.sql` · Ders isteri 6 (en az 2 procedure)

| Procedure | Görevi | Kurallar |
|---|---|---|
| `sp_kiralama_olustur` | Yeni kiralama oluşturur | 1, 2, 3, 4, 5, 7, 10 |
| `sp_arac_iade` | Aktif kiralamayı iade ile kapatır, ödemeyi alır | 6, 7, 8, 9 |
| `sp_kiralama_iptal` | Başlamamış kiralamayı iptal eder | 1, 7 |
| `sp_musteri_ekle` | Yeni müşteri kaydeder | — (Kural 2 için bilgi verir) |

Dördü de `CREATE PROCEDURE` ile tanımlanır ve `CALL` ile çağrılır. Hatalarda Türkçe mesajla `RAISE EXCEPTION` verilir. Her hatanın bir SQLSTATE kodu vardır, çoğunda da `HINT` bulunur. Ön yüz mesajı kullanıcıya doğrudan gösterebilir, koda göre de davranabilir. Başarılı çağrılar özet bilgiyi `RAISE NOTICE` ile verir.

## Güvenlik: neden SECURITY DEFINER?

| | SECURITY INVOKER | **SECURITY DEFINER** (seçilen) |
|---|---|---|
| Kimin yetkisiyle çalışır | Çağıranın | Procedure sahibinin |
| Personelin tablo yetkisi | `kiralama`, `odeme`, `arac` tablolarına INSERT/UPDATE vermek gerekir | Gerekmez |
| Kurallar atlatılabilir mi | Evet: personel procedure'ü atlayıp doğrudan INSERT yapabilir | Hayır: tek yazma yolu procedure'dür |

Personel ve uygulama rolü (08) tablolara doğrudan yazamayacak; işlemleri yalnızca bu procedure'lerle yapabilecek. Bu yüzden SECURITY DEFINER seçildi. SECURITY DEFINER'ın riskleri ve alınan önlemler:

- **search_path saldırısı:** Çağıran, kendi şemasına aynı adlı bir tablo ya da fonksiyon koyarak procedure'ün başka bir nesneyi kullanmasını sağlayabilir. Önlem olarak her procedure'de `SET search_path = public, pg_temp` vardır. `pg_temp` en sondadır, yani geçici nesneler public'tekilerin önüne geçemez.
- **Herkesin çalıştırması:** Yeni bir procedure'ün EXECUTE yetkisi varsayılan olarak `PUBLIC`'e verilir. 06'nın sonunda bu yetki `REVOKE` ile geri alınır; 08'de yalnızca ilgili rollere verilecek.
- **RLS uygulanmaz:** Procedure sahibin yetkisiyle çalıştığı için 08'deki RLS politikaları procedure içinde devreye girmez. Bu yüzden şube kontrolü (Kural 7) procedure'lerin içinde ayrıca ve açıkça yapılır.
- **Kimlik:** SECURITY DEFINER procedure içinde `current_user` procedure'ün sahibidir. Çağıran personel bu yüzden `fn_oturum_personeli()` (04) ile bulunur: `SET ROLE` yapılmışsa o rol (ön yüz `app_kullanici` ile bağlanıp `SET LOCAL ROLE` yapar), yoksa `session_user`. Ayrıntı: `yetkilendirme.md` bölüm 5–6.

### Kimlik ve şube kontrolü (Kural 7)

| Bağlanan kullanıcı | Kiralama oluşturma | İade / iptal |
|---|---|---|
| `personel` rolünde personel (ör. `personel_ist`) | Yalnızca kendi adına (`p_personel_id` kendisi) ve kendi şubesinin aracı | Yalnızca kendi şubesinin kiralamaları |
| `yonetici` rolünde personel | Herhangi bir personel adına; personelin şubesi aracın şubesi olmalı | Tüm şubeler |
| `muhasebe` rolünde personel | Yapamaz | Yapamaz |
| Personel olmayan kullanıcı (`app_kullanici`, `postgres`) | Ön yüz oturumdaki personeli `p_personel_id` ile bildirir; personelin şubesi aracın şubesi olmalı | Kısıt yok (yetkiyi 08'deki GRANT'lar belirler) |

Her durumda `p_personel_id` ile verilen personel aracın şubesinde çalışmalıdır ve rolü `muhasebe` olamaz.

## Hata kodları

| SQLSTATE | Ad | Ne zaman |
|---|---|---|
| `22004` | null_value_not_allowed | Zorunlu parametre boş |
| `22023` | invalid_parameter_value | Geçmiş başlangıç tarihi, süre 1–90 dışında, geçersiz ödeme yöntemi, kart son 4 hanesi eksik |
| `P0002` | no_data_found | Araç, müşteri, personel ya da kiralama yok |
| `42501` | insufficient_privilege | Başka şubenin aracı/kiralaması, başka personel adına işlem, muhasebe personeli (Kural 7) |
| `23514` | check_violation | Yaş ya da ehliyet süresi yetersiz (Kural 2), km azalması (Kural 8) |
| `23P01` | exclusion_violation | Tarih çakışması ya da araç henüz iade edilmemiş (Kural 1) |
| `55000` | object_not_in_prerequisite_state | Araç bakımda/pasif (Kural 3); kiralama tamamlanmış, iptal edilmiş, başlamamış (iade) ya da başlamış (iptal) |

---

## 1) `sp_kiralama_olustur`

```sql
CALL sp_kiralama_olustur(p_arac_id, p_musteri_id, p_personel_id, p_baslangic, p_bitis, NULL);
-- Dönüş: p_kiralama_id (INOUT) → oluşan kiralamanın numarası
```

| Parametre | Tip | Açıklama |
|---|---|---|
| `p_arac_id` | INTEGER | Kiralanacak araç |
| `p_musteri_id` | INTEGER | Müşteri |
| `p_personel_id` | INTEGER | Kiralamayı yapan personel |
| `p_baslangic` | DATE | Teslim günü (bugün ya da ileri bir tarih) |
| `p_bitis` | DATE | Planlanan iade günü; süre = `p_bitis − p_baslangic` (1–90 gün) |
| `p_kiralama_id` | INOUT INTEGER | Çağrıda `NULL` verilir; oluşan kiralama numarası döner |

### Akış

1. **Parametreler:** Boş değer olamaz. Başlangıç geçmişte olamaz, süre 1–90 gün olmalı.
2. **Kayıtlar:** Araç, müşteri ve personel var mı?
3. **Kural 7:** Oturumdaki personel yetkili mi (yukarıdaki tablo)? `p_personel_id` aracın şubesinde mi çalışıyor ve rolü muhasebe dışında mı?
4. **Kural 2:** Kiralamanın **başladığı güne göre** müşteri en az 21 yaşında, ehliyeti en az 2 yıllık mı? (Bugüne göre değil; ileri tarihli kiralamada müşteri o gün 21 olacaksa kabul edilir.)
5. **Kilit:** `SELECT ... FROM arac WHERE arac_id = ... FOR UPDATE`. Kilitten sonra araç satırı yeniden okunur.
6. **Kural 1, 3:** `fn_arac_musait_mi` müsaitliği kontrol eder. Araç müsait değilse mesaj nedeni ayrıca söyler:
   - araç bakımda/pasif → `55000`
   - araç gecikmiş bir kiralamadan henüz iade edilmemiş → `23P01`
   - başka bir kiralamayla tarih çakışması (çakışan kiralamanın tarihleri mesajda yer alır) → `23P01`
7. **Kural 5, 10:** Toplam ücret `fn_kiralama_ucreti` ile hesaplanır (indirim dahil). `gunluk_ucret` ve `baslangic_km` aracın kilitli satırından kopyalanır, kiralama eklenir. EXCLUDE kısıtı yine de ihlal edilirse (kilit sayesinde olmamalı) hata aynı Türkçe mesaja çevrilir.
8. Başlangıç bugünse araç `kirada` yapılır. İleri tarihli kiralamada aracın durumu değişmez.
9. `RAISE NOTICE` ile özet verilir, `p_kiralama_id` döner.

### Neden `FOR UPDATE`?

İki personel aynı aracı aynı anda kiralamaya çalışsın. Kilit yoksa iki işlem de `fn_arac_musait_mi`'den `TRUE` alır ve ikisi de kayıt eklemeye çalışır. EXCLUDE kısıtı tarihleri çakışan ikinci kaydı reddederdi, ama şu iki durumu yakalayamazdı:

- **Gecikmiş iade:** EXCLUDE yalnızca planlanan tarihlere bakar.
- **Durum değişikliği:** Kontrol ile ekleme arasında araç bakıma alınabilir.

`FOR UPDATE` ile aynı araç üzerindeki işlemler sıraya girer. İkinci işlem birincinin bitmesini bekler, sonra güncel veriyle kontrol yapar. Kilit yalnızca o aracın satırındadır; başka araçların kiralanması beklemez. İade ve iptal de aracı aynı şekilde kilitler.

### Hata mesajları

| Durum | SQLSTATE | Mesaj (örnek) |
|---|---|---|
| Boş parametre | 22004 | Araç, müşteri, personel, başlangıç ve bitiş tarihi boş bırakılamaz. |
| Geçmiş başlangıç | 22023 | Başlangıç tarihi (07.12.2026) geçmişte olamaz. |
| Süre 1–90 dışında | 22023 | Kiralama süresi 91 gün; süre en az 1, en fazla 90 gün olmalıdır. |
| Araç / müşteri / personel yok | P0002 | Araç bulunamadı (araç no: 999999). |
| Muhasebe oturumu ya da muhasebe personeli | 42501 | Muhasebe personeli (Damla Kaplan) kiralama yapamaz. |
| Başka personel adına (personel oturumu) | 42501 | Başka bir personel adına kiralama oluşturamazsınız. |
| Başka şubenin aracı | 42501 | Personel yalnızca kendi şubesindeki araçları kiralayabilir: 34 TJF 358 plakalı araç başka bir şubeye ait. |
| 21 yaş altı | 23514 | Müşteri en az 21 yaşında olmalıdır (kiralama başlangıcında 20 yaşında). |
| Ehliyet 2 yıldan yeni | 23514 | Müşterinin ehliyeti en az 2 yıllık olmalıdır (ehliyet tarihi: 08.12.2025). İpucu: müşteri 08.12.2027 tarihinden itibaren kiralama yapabilir. |
| Bakımda / pasif | 55000 | 34 JF 918 plakalı araç şu anda kiralanamaz (durum: bakımda). |
| İade edilmemiş araç | 23P01 | 34 JV 235 plakalı araç henüz iade edilmedi (planlanan iade: 04.12.2026). |
| Tarih çakışması | 23P01 | 35 KEJ 546 plakalı araç seçilen tarihlerde dolu: 09.11.2026 – 14.12.2026 arasında başka bir kiralaması var. |

Başarılı çağrının NOTICE'i:

```
Kiralama #50562 oluşturuldu: 34 TJF 358 plakalı araç, 08.12.2026 – 18.12.2026 (10 gün), günlük 2450.00 TL, indirim %10, toplam 22050.00 TL.
```

---

## 2) `sp_arac_iade`

```sql
CALL sp_arac_iade(p_kiralama_id, p_iade_km, p_odeme_yontemi, p_kart_son4);
-- örn: CALL sp_arac_iade(50562, 109636, 'kredi_karti', '4321');
```

| Parametre | Tip | Açıklama |
|---|---|---|
| `p_kiralama_id` | INTEGER | İade edilen kiralama |
| `p_iade_km` | INTEGER | İadedeki kilometre |
| `p_odeme_yontemi` | TEXT | `nakit`, `kredi_karti` ya da `havale`. Kalan bakiye yoksa kullanılmaz, NULL olabilir. |
| `p_kart_son4` | TEXT, varsayılan NULL | Yalnızca kredi kartında, kartın son 4 hanesi |

İade tarihi her zaman **bugündür** (`current_date`). Geçmiş bir tarihe iade kaydı girilemez.

### Akış

1. **Kiralama:** Kiralama satırı `FOR UPDATE` ile kilitlenir. Durumu `aktif` olmalı ve başlangıcı bugün ya da daha önce olmalı. Başlamamış kiralama iade alınamaz, iptal edilmelidir.
2. **Kural 7:** Araç `FOR UPDATE` ile kilitlenir. Oturumdaki personelin şubesi aracın şubesi mi?
3. **Kural 8:** `p_iade_km`, kiralamanın `baslangic_km` değerinden ve aracın kayıtlı km'sinden az olamaz.
4. **Kural 6:** Ceza `fn_gecikme_cezasi(kiralama, bugün)` ile hesaplanır: gecikme günü × kiralamadaki **tarihsel** günlük ücret × 1,5.
5. Kiralama güncellenir: `iade_tarihi = bugün`, `iade_km`, `ceza_tutari`, `durum = 'tamamlandi'`.
6. **Ödeme:** Kalan bakiye = `toplam_ucret + ceza − ödenenler`. Bakiye > 0 ise ödeme yöntemi doğrulanır ve bu tutarda ödeme kaydı eklenir. Fazla ödeme varsa NOTICE ile bildirilir.
7. **Araç ve Kural 9:** Aracın km'si `p_iade_km` olur. Yeni durumu şöyle belirlenir:
   - `iade_km − son bakım km'si (yoksa 0) ≥ 10.000` ise **`bakimda`** olur ve NOTICE verilir. Kural 3 sayesinde araç bakım yapılmadan yeniden kiralanamaz.
   - Değilse ve aracın bugün başlamış başka bir aktif kiralaması varsa (iade günü sonraki kiralamanın başlangıcı olabilir) `kirada` olur.
   - İkisi de değilse `musait` olur.
   - `pasif` araç `pasif` kalır.

### Hata mesajları

| Durum | SQLSTATE | Mesaj (örnek) |
|---|---|---|
| Boş kiralama ya da km | 22004 | Kiralama ve iade kilometresi boş bırakılamaz. |
| Kiralama yok | P0002 | Kiralama bulunamadı (kiralama no: 999999). |
| Zaten tamamlanmış | 55000 | Kiralama #1 zaten tamamlanmış (iade tarihi: 09.12.2023). |
| İptal edilmiş | 55000 | Kiralama #… iptal edilmiş; iade alınamaz. |
| Henüz başlamamış | 55000 | Kiralama #50563 henüz başlamadı (başlangıç: 28.12.2026); iade alınamaz. |
| Muhasebe oturumu / başka şube | 42501 | Kiralama #… başka bir şubeye ait; yalnızca kendi şubenizin kiralamalarında işlem yapabilirsiniz. |
| Km azalması | 23514 | İade kilometresi (184306) başlangıç kilometresinden (184307) az olamaz. |
| Geçersiz ödeme yöntemi | 22023 | Geçersiz ödeme yöntemi: cek. |
| Kart son 4 hane eksik | 22023 | Kredi kartı ödemesinde kartın son 4 hanesi girilmelidir. |

Başarılı çağrının NOTICE'leri (4 gün gecikmiş, bakım eşiğini aşmayan örnek ve bakım eşiğini aşan örnek):

```
Kiralama #49995 tamamlandı: 34 JV 235 plakalı araç, 1200 km yol, gecikme 4 gün, ceza 15600.00 TL, alınan ödeme 39000.00 TL (nakit).
Bakım gerekli: 35 KEJ 546 plakalı araç son bakımdan bu yana 10000 km yol yaptı; durumu "bakımda" yapıldı.
```

---

## 3) `sp_kiralama_iptal`

```sql
CALL sp_kiralama_iptal(p_kiralama_id, p_neden);
-- örn: CALL sp_kiralama_iptal(50563, 'Müşteri seyahatini erteledi');
```

| Parametre | Tip | Açıklama |
|---|---|---|
| `p_kiralama_id` | INTEGER | İptal edilecek kiralama |
| `p_neden` | TEXT | İptal nedeni; zorunlu, `kiralama.iptal_nedeni` kolonuna yazılır (en fazla 255 karakter) |

`iptal_nedeni` kolonu bu procedure için eklendi (`01`). `chk_kiralama_iptal_nedeni` kısıtı (`02`) nedenin yalnızca iptal edilen kiralamada bulunabilmesini sağlar. Test verisindeki eski iptallerde neden kaydı yoktur; bu yüzden zorunluluk kısıtta değil, procedure'de denetlenir.

### Akış

1. **Kiralama:** Kiralama satırı `FOR UPDATE` ile kilitlenir. Durumu `aktif` olmalı ve **başlamamış** olmalı (`baslangic > bugün`). Başlamış kiralama iptal edilemez, `sp_arac_iade` ile kapatılır.
2. **Kural 7:** Araç kilitlenir; oturumdaki personelin şubesi kontrol edilir.
3. Durum `iptal` yapılır ve neden kaydedilir. İptal edilen kiralama EXCLUDE kısıtının dışında kaldığı için aynı tarihler hemen başka bir kiralamaya açılır (testte gösterildi).
4. **Araç durumu:** Araç `kirada` görünüyor ama bugün başlamış başka aktif kiralaması yoksa `musait` yapılır ve NOTICE verilir.
5. Kiralama için önceden ödeme alınmışsa iade edilecek tutar NOTICE ile bildirilir. Ödeme kayıtları muhasebe izi olarak silinmez.

### Hata mesajları

| Durum | SQLSTATE | Mesaj (örnek) |
|---|---|---|
| Boş kiralama ya da neden | 22004 | Kiralama ve iptal nedeni boş bırakılamaz. |
| Kiralama yok | P0002 | Kiralama bulunamadı (kiralama no: …). |
| Tamamlanmış / zaten iptal | 55000 | Kiralama #1 iptal edilemez; durumu: tamamlandı. |
| Başlamış | 55000 | Kiralama #49349 başlamış (başlangıç: 09.11.2026); iptal edilemez. |
| Muhasebe oturumu / başka şube | 42501 | Kiralama #… başka bir şubeye ait; yalnızca kendi şubenizin kiralamalarında işlem yapabilirsiniz. |

---

## 4) `sp_musteri_ekle`

```sql
CALL sp_musteri_ekle(p_tc_no, p_ad, p_soyad, p_dogum_tarihi, p_telefon, p_ehliyet_no, p_ehliyet_tarihi, p_email, p_musteri_id);
-- örn: CALL sp_musteri_ekle('19999999980', 'Deniz', 'Örnek', '1995-04-12', '0532 123 45 67', 'ORN-1', '2016-06-01', 'deniz@ornek.com', NULL);
```

`p_email` isteğe bağlıdır. `p_musteri_id` INOUT'tur: NULL verilir, oluşan numara döner.

Şube personelinin `musteri` tablosunda hiçbir yetkisi yoktur. Müşteriyi bu procedure ile ekler, eklediği kaydı `v_musteri_maskeli` üzerinden maskeli görür.

### Akış

1. Muhasebe oturumu reddedilir (EXECUTE yetkisi de yoktur).
2. Zorunlu alanlar, uzunluklar, TC, e-posta ve telefon biçimi denetlenir. Telefon `0XXXXXXXXXX` biçimine getirilir, e-posta küçük harfe çevrilir.
3. Tarihler gelecekte olamaz; ehliyet 18 yaşından önce alınmış olamaz.
4. Kayıt eklenir. Tekrarı `uq_musteri_tc_no`, `uq_musteri_email` ve `uq_musteri_ehliyet_no` kısıtları engeller; procedure hatayı Türkçe mesaja çevirir.
5. Müşteri Kural 2'yi henüz sağlamıyorsa kayıt yine yapılır, kiralayabileceği tarih NOTICE ile bildirilir. Kural 2 kiralamanın başlangıç gününe göre `sp_kiralama_olustur` içinde denetlenir.

### Hata mesajları

| Durum | SQLSTATE | Mesaj (örnek) |
|---|---|---|
| Boş zorunlu alan | 22004 | TC no, ad, soyad, … boş bırakılamaz. |
| Geçersiz telefon, gelecekteki tarih, fazla uzun değer | 22023 | Telefon numarası geçersiz. |
| Geçersiz TC / e-posta, 18 yaşından önce ehliyet | 23514 | TC kimlik numarası 11 haneli olmalı ve 0 ile başlamamalıdır. |
| Tekrar eden TC / e-posta / ehliyet no | 23505 | Bu TC kimlik numarası başka bir müşteride kayıtlı. |
| Muhasebe oturumu | 42501 | Muhasebe personeli müşteri ekleyemez. |

---

## Testler

`tests/procedure_testleri.sql` gerçek test verisiyle çalışır. Her senaryo `BEGIN … ROLLBACK` içindedir, veritabanında iz bırakmaz. Hata testleri, hatayı yakalayıp gelen SQLSTATE'i beklenenle karşılaştıran yardımcı bir fonksiyonla çalışır. Son çalıştırmada **45/45 OK** alındı.

| Senaryo | Kontrol edilen |
|---|---|
| 1. Kiralama → aynı gün iade | Ücret ve km araçtan kopyalandı, %10 indirim, araç `kirada` → iade sonrası `musait`, km güncel, kart ödemesi alındı, bakiye 0 |
| 2. Gecikmiş kiralamanın iadesi | Ceza = gecikme × tarihsel ücret × 1,5; ödeme toplam + ceza; bakiye 0 |
| 3. Bakım eşiği | İade km'si son bakım + 10.000 → araç `bakimda`; ardından kiralama denemesi `55000` |
| 4. İleri tarihli kiralama → iptal | Araç `musait` kalır; başlamamış kiralama iade edilemez; iptal + neden kaydı; aynı tarihler yeniden kiralanabilir; ikinci iptal reddedilir |
| 5. Yeni müşteri → kiralama | Telefon ve e-posta tek biçime getirilir, yeni müşteriye hemen kiralama yapılır, boş e-posta NULL olur; 9 hata testi (tekrar eden TC/e-posta/ehliyet no, geçersiz TC/e-posta/telefon, 18 yaşından önce ehliyet, gelecekteki tarih, boş ad) |
| Hata durumları (19 test) | Çakışan tarih, iade edilmemiş araç, 21 yaş altı, yeni ehliyet, başka şube personeli, muhasebe personeli, bakımdaki araç, geçmiş tarih, 91 gün, olmayan araç, boş parametre, km azalması, tamamlanmış kiralamayı iade, olmayan kiralama, kart son 4 eksik, geçersiz ödeme yöntemi, başlamış/tamamlanmış kiralamayı iptal, boş iptal nedeni |
| Güvenlik | Dört procedure SECURITY DEFINER, `search_path=public, pg_temp`, PUBLIC'te EXECUTE yok |

Oturum kimliğine dayalı kontroller (`personel_ist`'in Ankara aracını kiralayamaması ve Ankara kiralamasını iade edememesi, başka personel adına kiralama, `muhasebe1`'in kiralama yapamaması) demo kullanıcılarla `tests/yetki_testleri.sh` içinde test edilir: hem kullanıcının kendi adıyla bağlanarak hem de ön yüz yolunda (`app_kullanici` + `SET LOCAL ROLE`). Son çalıştırma: **60/60 OK** (`tests/sonuclar/yetki_ozet.md`). Ön yüzde aynı kontroller `/kiralama/yeni` ve `/guvenlik-demo` sayfalarında görülebilir.
