# Normalizasyon

Bu bölüm, araç kiralama verisinin tek bir düz tablodan başlayarak adım adım Üçüncü Normal Form'a (3NF) nasıl getirildiğini anlatır. Her adımda hangi tabloların oluştuğu ve hangi fonksiyonel bağımlılıkların (FB) bulunduğu gösterilir.

**Gösterim:**
- `A → B`: A'nın değeri bilindiğinde B'nin değeri tek türlü belirlenir.
- `(A, B) → C`: Bileşik bir belirleyici.
- Örnek tablolarda anahtar alanlar **kalın** yazılmıştır.

---

## 1. Başlangıç: Normalize edilmemiş yapı (UNF)

Şirketin kiralamaları kâğıt formlardan bir hesap tablosuna aktardığını düşünelim. Her satır bir kiralama sözleşmesidir. Müşteri, araç, şube, personel ve ödeme bilgileri aynı satırda tutulur.

**kiralama_kaydi**

| **kiralama_no** | musteri_tc | musteri_adi | musteri_telefonlari | plaka | marka | model | yakit | sube_adi | sube_adresi | personel | baslangic | bitis | gunluk_ucret | odemeler |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1001 | 11111111110 | Ayşe Yılmaz | 0532 111 22 33, 0216 444 55 66 | 34 ABC 123 | Renault | Clio | benzin | Kadıköy | Caferağa Mah. Moda Cad. No:5, İstanbul | Mehmet Kaya | 2026-03-01 | 2026-03-05 | 1200 | 2400 nakit; 2400 kredi kartı (…4821) |
| 1002 | 11111111110 | Ayşe Yılmaz | 0532 111 22 33, 0216 444 55 66 | 34 DEF 456 | Toyota | Corolla | hibrit | Kadıköy | Caferağa Mah. Moda Cad. No:5, İstanbul | Mehmet Kaya | 2026-04-10 | 2026-04-17 | 1800 | 11340 havale |
| 1003 | 22222222220 | Ali Demir | 0533 222 33 44 | 06 XYZ 45 | Renault | Clio | benzin | Çankaya | Kızılay Mah. Atatürk Blv. No:12, Ankara | Elif Şahin | 2026-04-02 | 2026-04-04 | 1100 | 2200 kredi kartı (…1234) |
| 1004 | 22222222220 | Ali Demir | 0533 222 33 44 | 34 ABC 123 | Renault | Clio | benzin | Kadıköy | Moda Cd. No:5 Kadıköy, İstanbul | Mehmet Kaya | 2026-05-01 | 2026-05-03 | 1200 | 2400 nakit |
| 1005 | 33333333330 | Zeynep Koç | 0544 555 66 77, 0312 777 88 99 | 06 KLM 789 | Fiat | Egea | dizel | Çankaya | Kızılay Mah. Atatürk Blv. No:12, Ankara | Elif Şahin | 2026-05-10 | 2026-05-12 | 1000 | 1000 nakit; 1000 kredi kartı (…9876) |

Bu tablonun sorunları:

- **Çok değerli alanlar:** `musteri_telefonlari` ve `odemeler` hücrelerinde birden fazla değer var.
- **Birleşik alanlar:** `musteri_adi` (ad + soyad), `sube_adresi` (adres + il) ve ödeme metni (tutar + yöntem + kart) tek hücrede tutuluyor.
- **Tekrar eden bilgi:**
  - Ayşe Yılmaz'ın bilgileri iki kez yazılmış.
  - Kadıköy şubesinin adresi üç kez yazılmış.
  - "Renault Clio benzinlidir" bilgisi üç kez yazılmış.
  - 34 ABC 123 plakalı aracın marka ve modeli iki kez yazılmış.

### 1.1 Anomaliler

**Ekleme anomalisi**
- Yeni açılan Bornova şubesi henüz bir kiralama yapmadığı için tabloya eklenemez. Satırın anahtarı `kiralama_no`'dur ve boş bırakılamaz.
- Filoya yeni alınan bir araç ilk kez kiralanana kadar sisteme kaydedilemez.
- Henüz kiralama yapmamış bir müşteri kayıt olamaz.

**Güncelleme anomalisi**
- Kadıköy şubesi taşınırsa adresin 1001, 1002 ve 1004 numaralı satırların hepsinde değiştirilmesi gerekir. Birinin unutulması tutarsızlık yaratır.
- Bu tutarsızlık örnek veride zaten görülüyor: 1004 numaralı satırda aynı şubenin adresi "Moda Cd. No:5 Kadıköy" diye farklı yazılmış. Hangisinin doğru olduğu tablodan anlaşılamaz.
- Ayşe Yılmaz telefonunu değiştirirse iki satır güncellenmelidir.

**Silme anomalisi**
- 1002 numaralı kiralama silinirse, 34 DEF 456 plakalı aracın Kadıköy şubesine ait hibrit bir Toyota Corolla olduğu bilgisi de kaybolur. Bu araç hakkındaki tek kayıt o satırdır.
- Aynı şekilde 1005 silinirse Zeynep Koç'un müşteri bilgileri ve Fiat Egea modelinin varlığı tamamen kaybolur.

Bu anomalilerin ortak nedeni şudur: birbirinden bağımsız varlıklar (müşteri, araç, model, şube, ödeme) tek bir tabloda tutuluyor.

---

## 2. Birinci Normal Form (1NF)

**Kural:** Her hücre atomik (tek ve bölünmez) bir değer içermeli ve tekrar eden gruplar bulunmamalıdır.

Yapılanlar:

1. **Birleşik alanlar bölündü.**
   - `musteri_adi` → `musteri_ad`, `musteri_soyad`
   - `sube_adresi` → `sube_adres`, `sube_il`
   - Ödeme metni → `tutar`, `yontem`, `kart_son4`
2. **`odemeler` tekrar eden grubu satırlara açıldı.** Her ödeme ayrı bir satır oldu. Bir kiralamanın ödemelerini ayırt etmek için `odeme_sira` alanı eklendi. Tablonun anahtarı artık bileşiktir: **(kiralama_no, odeme_sira)**.
3. **`musteri_telefonlari` çok değerli alanı ele alındı.** Genel çözüm, telefonları ayrı bir tabloya taşımaktır: `musteri_telefon(musteri_tc, telefon)`. Bu projede ise iş gereği **müşteri başına tek iletişim telefonu** (cep telefonu) tutulmasına karar verildi. Böylece alan atomik hale geldi ve ek bir tabloya gerek kalmadı.

**kiralama_1nf** (ilk iki kiralamaya ait satırlar)

| **kiralama_no** | **odeme_sira** | musteri_tc | musteri_ad | musteri_soyad | musteri_telefon | plaka | marka | model | … | sube_adi | sube_adres | sube_il | … | tutar | yontem | kart_son4 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1001 | 1 | 11111111110 | Ayşe | Yılmaz | 0532 111 22 33 | 34 ABC 123 | Renault | Clio | … | Kadıköy | Caferağa Mah. Moda Cad. No:5 | İstanbul | … | 2400 | nakit | — |
| 1001 | 2 | 11111111110 | Ayşe | Yılmaz | 0532 111 22 33 | 34 ABC 123 | Renault | Clio | … | Kadıköy | Caferağa Mah. Moda Cad. No:5 | İstanbul | … | 2400 | kredi_karti | 4821 |
| 1002 | 1 | 11111111110 | Ayşe | Yılmaz | 0532 111 22 33 | 34 DEF 456 | Toyota | Corolla | … | Kadıköy | Caferağa Mah. Moda Cad. No:5 | İstanbul | … | 11340 | havale | — |

Tablo artık 1NF'dedir, ancak tekrar daha da artmıştır. 1001 numaralı kiralamanın bütün bilgileri, ödeme sayısı kadar (iki kez) yazılmıştır.

**1NF'deki fonksiyonel bağımlılıklar:**

```
(kiralama_no, odeme_sira) → tutar, yontem, kart_son4
kiralama_no               → musteri_tc, plaka, personel, baslangic, bitis, gunluk_ucret,
                            musteri_ad, musteri_soyad, ..., marka, model, sube_adi, ...
```

---

## 3. İkinci Normal Form (2NF)

**Kural:** Tablo 1NF'de olmalı ve anahtar olmayan her alan **anahtarın tamamına** bağlı olmalıdır. Bileşik anahtarın yalnızca bir parçasına bağlı alan (kısmi bağımlılık) bulunmamalıdır.

`kiralama_1nf` tablosunun anahtarı **(kiralama_no, odeme_sira)** bileşik anahtarıdır.

- `tutar`, `yontem` ve `kart_son4` anahtarın tamamına bağlıdır. Hangi ödemeden söz edildiğini bilmek için iki parça da gerekir.
- Müşteri, araç, şube, personel ve tarih bilgileri ise yalnızca `kiralama_no` alanına bağlıdır. Ödemenin sırası, kiralamanın hangi araçla yapıldığını değiştirmez.

```
kiralama_no → musteri_tc, plaka, baslangic, bitis, ...     ← KISMİ BAĞIMLILIK
```

Kısmi bağımlılık, kiralama bilgilerini ayrı bir tabloya taşıyarak giderilir:

| Tablo | Anahtar | Fonksiyonel bağımlılık |
|---|---|---|
| **odeme_2nf**(kiralama_no, odeme_sira, tutar, yontem, kart_son4) | (kiralama_no, odeme_sira) | (kiralama_no, odeme_sira) → tutar, yontem, kart_son4 |
| **kiralama_2nf**(kiralama_no, musteri_tc, musteri_ad, …, plaka, marka, model, yakit, sube_adi, sube_adres, sube_il, personel, baslangic, bitis, gunluk_ucret) | kiralama_no | kiralama_no → diğer bütün alanlar |

`kiralama_2nf` tablosunun anahtarı tek alanlı olduğu için kısmi bağımlılık içermesi mümkün değildir; tablo kendiliğinden 2NF'dedir. Kiralama bilgilerinin ödeme sayısı kadar tekrarlanması sorunu da böylece ortadan kalkar.

---

## 4. Üçüncü Normal Form (3NF)

**Kural:** Tablo 2NF'de olmalı ve anahtar olmayan hiçbir alan başka bir anahtar olmayan alan üzerinden **dolaylı olarak** (geçişli bağımlılıkla) anahtara bağlı olmamalıdır. `A → B` ve `B → C` varsa, B bir aday anahtar değilse, `A → C` geçişli bağımlılıktır.

`kiralama_2nf` tablosundaki bağımlılıklar incelendiğinde şu zincirler görülür:

```
kiralama_no → musteri_tc → musteri_ad, musteri_soyad, musteri_telefon,
                           dogum_tarihi, ehliyet_no, ehliyet_tarihi

kiralama_no → plaka → model, renk, model_yili, km, sube_adi
                      model → marka, yakit_tipi, vites, segment           (arac → model → marka)
                      sube_adi → sube_adres, sube_il, sube_telefon        (kiralama → arac → sube)

kiralama_no → personel → personel_ad, personel_soyad, personel_rol, personel_sube
```

Örneğin `kiralama_no → plaka` ve `plaka → sube_adi` olduğu için `sube_adi` kiralamaya **araç üzerinden** bağlıdır. Kiralamanın kendisinin bir niteliği değildir. Aynı şekilde `marka` bilgisi araca doğrudan değil, **model üzerinden** bağlıdır. Clio'nun Renault'ya ait olması plakadan bağımsız bir gerçektir.

Her belirleyici kendi tablosuna ayrılarak geçişli bağımlılıklar giderilir:

| Tablo | Anahtar | Fonksiyonel bağımlılıklar | Giderilen bağımlılık |
|---|---|---|---|
| **musteri**(tc_no, ad, soyad, telefon, dogum_tarihi, ehliyet_no, ehliyet_tarihi, …) | tc_no | tc_no → ad, soyad, telefon, … | kiralama → musteri_tc → ad |
| **sube**(sube_adi, adres, il, telefon) | sube_adi | sube_adi → adres, il, telefon | kiralama → arac → sube → adres |
| **marka**(marka_adi) | marka_adi | — | model → marka |
| **model**(marka_adi, model_adi, yakit_tipi, vites, segment) | (marka_adi, model_adi) | (marka_adi, model_adi) → yakit_tipi, vites, segment | arac → model → yakit_tipi |
| **arac**(plaka, marka_adi, model_adi, sube_adi, model_yili, renk, km, gunluk_ucret, durum) | plaka | plaka → (marka_adi, model_adi), sube_adi, renk, … | kiralama → plaka → model |
| **personel**(personel_no, ad, soyad, rol, sube_adi, …) | personel_no | personel_no → ad, soyad, rol, sube_adi | kiralama → personel → ad |
| **kiralama**(kiralama_no, musteri_tc, plaka, personel_no, baslangic, bitis, gunluk_ucret, …) | kiralama_no | kiralama_no → musteri_tc, plaka, personel_no, baslangic, bitis, … | — |
| **odeme**(kiralama_no, odeme_sira, tutar, yontem, kart_son4) | (kiralama_no, odeme_sira) | 2NF'den değişmeden gelir | — |

**İki noktaya dikkat:**

- **`model` tablosunun bileşik anahtarı:** Model adı tek başına bir modeli belirlemez; farklı markaların aynı adlı modeli olabilir. Bu yüzden anahtar **(marka_adi, model_adi)** bileşiğidir. `yakit_tipi` bu anahtarın tamamına bağlı olduğu için tablo 2NF'yi de sağlar.
- **Kiralamanın şubesi:** Kiralama tablosunda şube bilgisi tutulmaz. Bir kiralamanın hangi şubeye ait olduğu `kiralama → arac → sube` yoluyla bulunur. Kiralamaya ayrıca `sube_adi` eklemek, tam olarak burada giderilen geçişli bağımlılığı geri getirmek olurdu.

### 4.1 Bakım tablosu

Bakım kayıtları kiralama formundan değil, ayrı bir iş belgesinden (servis formu) gelir. Yine de aynı analiz uygulanır. Bir bakım kaydı; aracın plakası, bakım tarihi, km, yapılan işlemler ve maliyetten oluşur. Aracın marka, model ve şube bilgileri `arac` tablosunda zaten bulunduğu için bakım tablosunda yalnızca araca bir referans tutulur:

```
bakim_no → plaka, bakim_tarihi, bakim_km, aciklama, maliyet
```

Böylece toplam **9 tablo** elde edilir:

> sube, personel, marka, model, arac, musteri, kiralama, odeme, bakim

### 4.2 Vekil anahtarlara geçiş

3NF analizi doğal anahtarlarla yapıldı: tc_no, plaka, şube adı, (marka, model adı). Fiziksel tasarımda her tabloya anlamsız ve değişmeyen bir vekil anahtar eklendi (`<tablo>_id INTEGER GENERATED ALWAYS AS IDENTITY`). FK'ler bu anahtarları gösterir.

- **Neden:** Plaka değişebilir, bir isim yanlış yazılmış olabilir. Doğal anahtar FK olarak kullanılsaydı her düzeltmenin bütün bağlı tablolara yayılması gerekirdi.
- **Doğal anahtarlar korunur:** Doğal anahtarlar silinmez, `UNIQUE` kısıtıyla aday anahtar olarak kalır. Böylece aynı plakalı iki araç ya da aynı TC kimlik numaralı iki müşteri girilemez.
- **Ödeme anahtarı:** Ödemenin bileşik anahtarı **(kiralama_no, odeme_sira)**, tek alanlı `odeme_id` ile değiştirildi. Ödemelerin sırası `odeme_zamani` alanından anlaşılır.

Vekil anahtarlar fonksiyonel bağımlılıkları değiştirmez; her tabloya yalnızca yeni bir aday anahtar ekler. Bu nedenle tablolar 3NF'de kalır.

---

## 5. Sonuç: Nihai 9 tablonun 3NF gerekçesi

Bir tablonun 3NF'de olması için her `X → A` bağımlılığında şu iki koşuldan biri sağlanmalıdır: ya X bir süper anahtardır, ya da A bir aday anahtarın parçasıdır. Aşağıdaki tabloda her tablonun bütün belirleyicilerinin aday anahtar olduğu görülür. Bu, 3NF'den daha güçlü olan **BCNF**'yi de sağlar.

| Tablo | Aday anahtarlar | Bağımlılıklar | Gerekçe |
|---|---|---|---|
| sube | sube_id, ad | sube_id → ad, il, adres, telefon | İl, adres ve telefon yalnızca şubeye bağlıdır. |
| personel | personel_id, db_kullanici | personel_id → sube_id, ad, soyad, rol, db_kullanici, ise_giris_tarihi | Şube bilgisi FK ile tutulur, şubenin adresi personelde yoktur. |
| marka | marka_id, ad | marka_id → ad | İki kolonlu, iki kolon da anahtardır. |
| model | model_id, (marka_id, ad) | model_id → marka_id, ad, yakit_tipi, vites, segment | Teknik özellikler modele aittir, araçta tekrar etmez. |
| arac | arac_id, plaka | arac_id → model_id, sube_id, plaka, model_yili, renk, km, gunluk_ucret, durum | Marka araçta tutulmaz, model üzerinden bulunur. |
| musteri | musteri_id, tc_no, ehliyet_no, email | musteri_id → ad, soyad, dogum_tarihi, telefon, … | Bütün belirleyiciler aday anahtardır. |
| kiralama | kiralama_id | kiralama_id → arac_id, musteri_id, personel_id, tarihler, km, ücretler, durum | Müşteri, araç ve şube bilgileri yalnızca FK ile gösterilir. Kopya alanlar için bkz. bölüm 6. |
| odeme | odeme_id | odeme_id → kiralama_id, tutar, odeme_zamani, yontem, kart_son4 | Kiralama bilgileri tekrar etmez. |
| bakim | bakim_id | bakim_id → arac_id, bakim_tarihi, bakim_km, aciklama, maliyet | Araç bilgileri tekrar etmez. |

Başlangıçtaki anomaliler artık oluşmaz:

- **Ekleme:** Yeni bir şube, araç ya da müşteri, hiç kiralaması olmadan kendi tablosuna eklenebilir.
- **Güncelleme:** Şube adresi tek bir satırda, `sube` tablosunda tutulur. Güncellemesi bütün kiralamalara kendiliğinden yansır.
- **Silme:** Bir kiralamanın iptali (`durum = 'iptal'`) araç, model ya da müşteri bilgisini etkilemez.

---

## 6. Bilinçli tasarım kararı: Kiralama anındaki değerlerin saklanması

### 6.1 `kiralama.gunluk_ucret` (tarihsel fiyat)

`arac.gunluk_ucret` aracın **güncel liste fiyatıdır** ve zamanla değişir. `kiralama.gunluk_ucret` ise kiralama yapıldığı anda geçerli olan fiyatın kopyasıdır. Kiralama oluşturulurken procedure bu değeri araçtan kopyalar, sonrasında değer bir daha değişmez.

**Neden kopyalanıyor?** Kopyalanmasaydı tutar her seferinde `kiralama → arac → gunluk_ucret` yoluyla hesaplanırdı. Bu durumda aracın fiyatına yapılan her zam, **geçmiş kiralamaların tutarını da değiştirirdi**. Örnek:

- 34 ABC 123 plakalı araç Mart'ta günlüğü 1200 TL'den 4 gün kiralandı. Sözleşme tutarı 4800 TL.
- Haziran'da aracın fiyatı 1350 TL'ye çıkarıldı.
- Fiyat yalnızca araç tablosunda tutulsaydı, Mart kiralaması raporlarda 5400 TL görünürdü. Bu tutar müşterinin imzaladığı sözleşmeyle ve alınan ödemeyle çelişir.

Bu durum normalizasyonun önlemeye çalıştığı türden bir güncelleme anomalisidir; kaynağı ise tekrarlanan veri değil, eksik saklanan veridir.

**Neden normalizasyon ihlali değil?** Geçişli bağımlılıktan söz edebilmek için `kiralama.arac_id → kiralama.gunluk_ucret` bağımlılığının geçerli olması gerekir. Bu bağımlılık geçerli değildir: aynı araç (aynı `arac_id`) farklı kiralamalarda farklı fiyatlarla kiralanabilir.

```
kiralama 1001: arac_id = 7, gunluk_ucret = 1200   (Mart)
kiralama 1042: arac_id = 7, gunluk_ucret = 1350   (Haziran)
```

Dolayısıyla `kiralama.gunluk_ucret`, aracın fiyatının bir kopyası değildir. **Bu sözleşmede anlaşılan fiyat** olarak yalnızca `kiralama_id` alanına bağlı, bağımsız bir gerçektir. Bağımlılık `kiralama_id → gunluk_ucret` biçimindedir; tablo 3NF'de kalır. Muhasebe ve hukuk açısından da sözleşme anındaki fiyatın değiştirilemez biçimde saklanması gerekir.

### 6.2 Aynı mantıkla saklanan diğer alanlar

| Alan | Neden saklanıyor | 3NF açısından durumu |
|---|---|---|
| `kiralama.baslangic_km` | `arac.km` her iadede güncellenir. Teslim anındaki km başka hiçbir yerden geri bulunamaz. | `arac_id → baslangic_km` geçerli değildir. Bağımsız bir gerçektir, ihlal yoktur. |
| `kiralama.toplam_ucret` | İndirim uygulanmış **sözleşme tutarı**. | Aşağıdaki nota bakın. |
| `kiralama.ceza_tutari` | İade anında hesaplanan geç iade cezası. | Aşağıdaki nota bakın. |
| `arac.durum = 'kirada'` | Aracın o an kirada olup olmadığı hızlıca sorgulanabilsin diye tutulur. | Aşağıdaki nota bakın. |

**Not (kontrollü türetilmiş alanlar):** Açıkça belirtmek gerekir ki son üç alan, aynı satırdaki başka alanlardan türetilebilir:

- `(baslangic, bitis, gunluk_ucret) → toplam_ucret`
- `(bitis, iade_tarihi, gunluk_ucret) → ceza_tutari`
- Aktif bir kiralamanın varlığı → `arac.durum = 'kirada'`

Kesin bir dille söylemek gerekirse, bu alanlar türetilmiş alanlardır ve kontrollü bir denormalizasyondur. Bu tercih şu gerekçelerle bilinçli olarak yapılmıştır:

1. **İndirim ve ceza oranları da zamanla değişebilir.** Bugünkü %10 / %20 kuralı ileride değişse bile, geçmiş sözleşmenin tutarı sözleşme anındaki kurala göre kalmalıdır. Bu açıdan `toplam_ucret` de, `gunluk_ucret` gibi tarihsel bir değerdir.
2. **Tutarlılık veritabanında korunur.** Bu alanlara yalnızca kiralama ve iade procedure'leri yazar, hesaplamayı da kullanıcı tanımlı fonksiyonlarla yapar. Uygulama rolünün tablolara doğrudan yazma yetkisi yoktur. Bu yüzden türetilmiş alanlar elle bozulamaz.
3. **Raporlama performansı.** Gelir raporları her satır için tutarı yeniden hesaplamak zorunda kalmaz.

`arac.durum` alanının yalnızca `kirada` değeri türetilebilir. `bakimda` ve `pasif` değerleri başka hiçbir veriden çıkarılamaz; bu yüzden alan zaten tutulmak zorundadır.
