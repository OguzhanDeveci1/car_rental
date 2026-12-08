# View'lar

Tanımlar `sql/05_viewlar.sql` dosyasındadır, testler `tests/view_testleri.sql` dosyasındadır.

- **Ders isteri 7 (en az 5 view):** 8 normal view.
- **Ders isteri 5 (performans):** 1 materialized view.
- **Ders isteri 9 (maskeleme):** Müşteri verisini maskeli sunan 2 view.

Örnek çıktılar `03_test_verisi.sql` ile üretilen veriden alınmıştır. Geniş view'larda seçili kolonlar gösterilmiştir; tarihler kurulum gününe (burada 2026-12-08) göredir. "Kullanan rol" sütunu, `08_roller_yetkiler.sql` adımında verilecek yetkilerin planıdır.

## Özet

| View | Amaç | Kullanan rol | Satır | security_barrier |
|---|---|---|---|---|
| `v_musait_araclar` | Bugün kiralanabilir araçlar | Şube personeli, uygulama, yönetici | 72 | — |
| `v_aktif_kiralamalar` | Devam eden kiralamalar, kalan gün | Şube personeli, yönetici, uygulama | 120 | — |
| `v_geciken_iadeler` | İadesi gecikenler ve tahmini ceza | Şube personeli, yönetici | 21 | — |
| `v_bakimi_yaklasan_araclar` | Bakım planlaması (Kural 9) | Yönetici, şube personeli | 28 | — |
| `v_musteri_maskeli` | Maskeli müşteri listesi | Şube personeli, uygulama | 10.000 | ✅ |
| `v_musteri_kiralama_gecmisi` | Müşteri bazında kiralama özeti | Yönetici, şube personeli, uygulama | 10.000 | ✅ |
| `v_odeme_ozeti` | Tahsilat durumu, kalan bakiye | Muhasebe, yönetici | 49.112 | — |
| `v_sube_aylik_gelir` | Şube × ay gelir (her seferinde hesaplanır) | Yönetici, muhasebe | 222 | — |
| `mv_sube_aylik_gelir` | Aynı raporun materialized hali | Yönetici, muhasebe | 222 | — |

---

## 1. `v_musait_araclar`

**Amaç:** Yeni kiralama ekranında bugün kiralanabilecek araçları listeler. Bir araç şu iki koşulu birlikte sağlıyorsa listeye girer:
- Durumu `musait`.
- `fn_arac_musait_mi(arac_id, bugün, yarın)` fonksiyonu `true` döndürüyor; yani iptal dışı bir kiralamayla çakışmıyor ve gecikmiş bir iadesi yok.

Müsaitlik kuralı yalnızca bu fonksiyonda tanımlıdır; view onu yeniden yazmaz.

**Kullanan rol:** `rol_sube_personeli` (RLS ile yalnızca kendi şubesi), `app_kullanici`, `rol_yonetici`

**Kolonlar:** arac_id, plaka, marka, model, segment, yakit_tipi, vites, model_yili, km, gunluk_ucret, sube_id, sube_adi, il

| plaka | marka | model | segment | yakit_tipi | vites | model_yili | km | gunluk_ucret | sube_adi |
|---|---|---|---|---|---|---|---|---|---|
| 34 TJF 358 | Volkswagen | Passat | orta | dizel | otomatik | 2022 | 108786 | 2450.00 | İstanbul Kadıköy Şubesi |
| 34 ZU 487 | Honda | Civic | orta | benzin | otomatik | 2021 | 91444 | 1500.00 | İstanbul Kadıköy Şubesi |
| 34 BMD 830 | Ford | Focus | orta | benzin | manuel | 2020 | 150080 | 2200.00 | İstanbul Kadıköy Şubesi |

**Kontrol:** Durumu `musait` olan 72 aracın 72'si listede. Listede kirada ya da bakımda olan araç yok.

## 2. `v_aktif_kiralamalar`

**Amaç:** Devam eden kiralamaları müşteri, araç, şube ve personel bilgileriyle birlikte gösterir.
- `kalan_gun = bitis − bugün`; değer negatifse kiralama gecikmiştir (`gecikmis = true`).
- Müşteri telefonu maskelidir.

**Kullanan rol:** `rol_sube_personeli` (RLS ile yalnızca kendi şubesi), `rol_yonetici`, `app_kullanici`

**Kolonlar:** kiralama_id, musteri_id, musteri_ad_soyad, musteri_telefon_maskeli, arac_id, plaka, marka_model, sube_id, sube_adi, personel_ad_soyad, baslangic, bitis, kalan_gun, gecikmis, gunluk_ucret, toplam_ucret

| kiralama_id | musteri_ad_soyad | musteri_telefon_maskeli | plaka | marka_model | sube_adi | baslangic | bitis | kalan_gun | gecikmis |
|---|---|---|---|---|---|---|---|---|---|
| 50488 | Hasan Güneş | 0531 *** 10 74 | 34 BPF 493 | Dacia Jogger | İstanbul Kadıköy Şubesi | 2026-12-06 | 2027-01-10 | 33 | false |
| 50479 | Esra Taş | 0535 *** 95 64 | 61 PV 813 | Peugeot 3008 | Trabzon Merkez Şubesi | 2026-12-05 | 2027-01-09 | 32 | false |
| 50494 | Mehmet Özkan | 0554 *** 66 79 | 06 HLR 839 | Mercedes-Benz GLC 220 d | Ankara Çankaya Şubesi | 2026-12-06 | 2027-01-06 | 29 | false |

**Kontrol:** 120 aktif kiralamanın hepsi listede; 21'i gecikmiş ve bunların hepsinde `kalan_gun < 0`.

## 3. `v_geciken_iadeler`

**Amaç:** Planlanan bitişi geçmiş ama iade edilmemiş kiralamaları listeler. Her kiralama için şunlar gösterilir:
- Gecikme gün sayısı.
- Müşteriye ulaşmak için maskeli telefon.
- Araç bugün iade edilse oluşacak tahmini ceza: `fn_gecikme_cezasi(kiralama_id, bugün)` (Kural 6).

**Kullanan rol:** `rol_sube_personeli` (RLS ile yalnızca kendi şubesi), `rol_yonetici`

**Kolonlar:** kiralama_id, musteri_id, musteri_ad_soyad, musteri_telefon_maskeli, plaka, marka_model, sube_id, sube_adi, baslangic, bitis, gecikme_gun, gunluk_ucret, tahmini_ceza

| kiralama_id | musteri_ad_soyad | musteri_telefon_maskeli | plaka | sube_adi | bitis | gecikme_gun | gunluk_ucret | tahmini_ceza |
|---|---|---|---|---|---|---|---|---|
| 49995 | Mert Işık | 0542 *** 04 31 | 34 JV 235 | İstanbul Kadıköy Şubesi | 2026-12-04 | 4 | 2600.00 | 15600.00 |
| 50348 | Cem Aslan | 0541 *** 72 85 | 16 YH 382 | Bursa Nilüfer Şubesi | 2026-12-04 | 4 | 5500.00 | 33000.00 |
| 50386 | Mustafa Kaplan | 0537 *** 13 67 | 07 NGN 593 | Antalya Havalimanı Şubesi | 2026-12-04 | 4 | 3650.00 | 21900.00 |

**Kontrol:**
- 21 kaydın hepsinde `bitis < bugün` ve gecikme 1–4 gün arasında.
- Her tahmini ceza `gecikme × ücret × 1,5` formülüne uyuyor. Örnek: 4 × 2600 × 1,5 = 15.600.
- Kayıtlar, `v_aktif_kiralamalar` içindeki gecikmiş kayıtlarla birebir aynı.

## 4. `v_bakimi_yaklasan_araclar`

**Amaç:** Kural 9 (her 10.000 km'de bir bakım) için bakım planlaması yapar.
- Son bakım km'sinden bu yana 9.000 km veya daha fazla yol yapmış araçları listeler.
- Hiç bakım kaydı olmayan araçta aracın km'sinin tamamı esas alınır.
- `bakima_kalan_km` negatifse bakım gecikmiştir.
- Filodan çıkarılmış (`pasif`) araçlar listelenmez.

**Kullanan rol:** `rol_yonetici`, `rol_sube_personeli` (RLS ile yalnızca kendi şubesi)

**Kolonlar:** arac_id, plaka, marka_model, durum, sube_id, sube_adi, km, son_bakim_km, son_bakim_tarihi, son_bakimdan_beri_km, bakima_kalan_km, bakim_durumu

| plaka | marka_model | durum | km | son_bakim_km | son_bakim_tarihi | son_bakimdan_beri_km | bakima_kalan_km | bakim_durumu |
|---|---|---|---|---|---|---|---|---|
| 34 ER 408 | Peugeot 2008 | bakimda | 51580 | 40069 | 2026-03-20 | 11511 | -1511 | gecikmiş |
| 34 JTS 748 | Ford Focus | bakimda | 191663 | 180238 | 2026-06-19 | 11425 | -1425 | gecikmiş |
| 34 JF 918 | Skoda Kodiaq | bakimda | 80285 | 70110 | 2026-05-08 | 10175 | -175 | gecikmiş |

**Kontrol:** Listede 28 araç var: bakımdaki 5 aracın hepsi (`gecikmiş`), ayrıca 16 kirada ve 7 müsait araç (`yaklaşıyor`). Bakım süresi gecikmiş tek araçlar, zaten bakıma alınmış olanlardır. Bu durum test verisinin Kural 9 ile tutarlı olduğunu gösterir.

## 5. `v_musteri_maskeli`

**Amaç:** Müşteri bilgilerini maskeli olarak sunar. Şube personeli müşterileri **yalnızca** bu view'dan görür; `musteri` tablosuna doğrudan erişimi yoktur.
- `tc_no`, `telefon` ve `email` alanları `fn_maskele_*` fonksiyonlarıyla maskelenir.
- `ehliyet_no` tamamen gizlenir (`***`).
- Doğum ve ehliyet tarihi yerine yaş ve ehliyet yılı verilir. `kiralayabilir` kolonu, personelin Kural 2'yi ham tarihleri görmeden kontrol edebilmesini sağlar.
- Ham kimlik kolonları (`tc_no`, `telefon`, `email`, `dogum_tarihi`, `ehliyet_tarihi`) bu view'da **yoktur**.

**Kullanan rol:** `rol_sube_personeli`, `app_kullanici`

**Kolonlar:** musteri_id, ad, soyad, tc_no_maskeli, telefon_maskeli, email_maskeli, ehliyet_no, yas, ehliyet_yili, kiralayabilir, kayit_tarihi

| musteri_id | ad | soyad | tc_no_maskeli | telefon_maskeli | email_maskeli | ehliyet_no | yas | ehliyet_yili | kiralayabilir |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Fatma | Şimşek | 394******22 | 0535 *** 57 45 | f***1@example.com | *** | 41 | 23 | true |
| 2 | Ahmet | Tekin | 677******91 | 0543 *** 09 36 | a***2@example.net | *** | 61 | 42 | true |
| 3 | Selin | Yavuz | 959******44 | 0541 *** 44 37 | NULL | *** | 21 | 2 | true |

**Kontrol:**
- Kolon listesinde ham kimlik kolonu yok.
- 10.000 satırın hepsinde TC ve telefon maskeli, ehliyet no `***`.
- E-postası olmayan 501 müşteride sonuç NULL.

## 6. `v_musteri_kiralama_gecmisi`

**Amaç:** Müşteri bazında kiralama özeti sunar (CRM ve sadakat için).
- **Sayılar:** Kiralama sayısı, iptal sayısı (ayrı), toplam harcama (`toplam_ucret + ceza_tutari`, iptaller hariç), son kiralama tarihi ve en çok kiralanan segment (`mode()`).
- **Hiç kiralaması olmayanlar:** 0 değerleriyle listelenir.
- **Kimlik:** Bilgiler maskelidir.

**Kullanan rol:** `rol_yonetici`, `rol_sube_personeli`, `app_kullanici`

**Kolonlar:** musteri_id, musteri_ad_soyad, tc_no_maskeli, telefon_maskeli, kiralama_sayisi, iptal_sayisi, toplam_harcama, son_kiralama_tarihi, en_cok_segment

| musteri_id | musteri_ad_soyad | tc_no_maskeli | kiralama_sayisi | iptal_sayisi | toplam_harcama | son_kiralama_tarihi | en_cok_segment |
|---|---|---|---|---|---|---|---|
| 4698 | Nur Erdoğan | 581******05 | 13 | 1 | 253278.00 | 2026-09-25 | ekonomi |
| 373 | Gizem Can | 175******23 | 15 | 0 | 235660.00 | 2026-10-22 | suv |
| 8867 | Damla Şimşek | 120******01 | 15 | 0 | 232939.00 | 2026-08-28 | ekonomi |

**Kontrol:**
- Kiralama, iptal ve harcama toplamları `kiralama` tablosuyla birebir aynı (fark 0).
- 2.828 müşterinin hiç kiralaması yok. Bunlar, 3 yıllık pencerenin başında 21 yaşını veya 2 yıllık ehliyeti doldurmamış müşterilerdir.

## 7. `v_odeme_ozeti`

**Amaç:** Muhasebe için kiralama bazında tahsilat durumunu gösterir.
- **Tutarlar:** `beklenen_tutar = toplam_ucret + ceza_tutari`; `odenen_tutar`, ödemelerin toplamı; `kalan_bakiye`, ikisinin farkı.
- **Ödeme durumu:** `odenmedi`, `kismi`, `odendi` ya da `fazla_odeme`.
- **İptaller:** Tahsilat beklenmediği için listelenmez.

**Kullanan rol:** `rol_muhasebe`, `rol_yonetici`

**Kolonlar:** kiralama_id, kiralama_durumu, sube_id, sube_adi, plaka, musteri_id, musteri_ad_soyad, baslangic, iade_tarihi, toplam_ucret, ceza_tutari, beklenen_tutar, odenen_tutar, kalan_bakiye, odeme_sayisi, son_odeme_zamani, odeme_durumu

| kiralama_id | kiralama_durumu | sube_adi | beklenen_tutar | odenen_tutar | kalan_bakiye | odeme_sayisi | odeme_durumu |
|---|---|---|---|---|---|---|---|
| 50514 | tamamlandi | Trabzon Merkez Şubesi | 1350.00 | 1350.00 | 0.00 | 2 | odendi |
| 50512 | tamamlandi | Bursa Nilüfer Şubesi | 900.00 | 900.00 | 0.00 | 1 | odendi |
| 49314 | aktif | İstanbul Kadıköy Şubesi | 96000.00 | 0.00 | 96000.00 | 0 | odenmedi |

**Kontrol:**
- 48.992 tamamlanmış kiralamanın hepsi `odendi` ve hepsinin bakiyesi 0. Toplam 311.543.826 TL beklendi, aynı tutar ödendi.
- 120 aktif kiralama `odenmedi` durumunda, çünkü test verisinde ödeme iadede alınıyor.
- Listede iptal edilmiş kiralama yok.

## 8. `v_sube_aylik_gelir` ve `mv_sube_aylik_gelir`

**Amaç:** Şube × ay gelir raporu. Her satırda kiralama sayısı, toplam gelir (`toplam_ucret + ceza_tutari`), ortalama kiralama süresi ve ortalama günlük ücret bulunur.
- Gelir, kiralamanın başladığı aya yazılır.
- İptaller hariçtir; aktif kiralamalar sözleşme tutarıyla dahildir.

| | `v_sube_aylik_gelir` | `mv_sube_aylik_gelir` |
|---|---|---|
| Tür | Normal view | Materialized view |
| Hesaplama | Her sorguda ~50.000 kiralamayı yeniden toplar | Sonuç diskte saklanır (~222 satır) |
| Güncellik | Her zaman güncel | `REFRESH` edilene kadar sabit |
| Tanım | Sorgunun kendisi | `SELECT ... FROM v_sube_aylik_gelir` (tek kaynak) |
| Amaç | Performans karşılaştırmasında "önce" | Performans karşılaştırmasında "sonra" (İster 5) |

**Yenileme:** `REFRESH MATERIALIZED VIEW CONCURRENTLY mv_sube_aylik_gelir;`
- `CONCURRENTLY` seçeneği, yenileme sırasında okumaları kilitlemez.
- Bunun için MV üzerinde en az bir UNIQUE index gerekir: `uq_mv_sube_aylik_gelir (sube_id, ay)`.

**Kullanan rol:** `rol_yonetici`, `rol_muhasebe`

**Kolonlar:** sube_id, sube_adi, ay, kiralama_sayisi, toplam_gelir, ort_kiralama_suresi, ort_gunluk_ucret

| sube_adi | ay | kiralama_sayisi | toplam_gelir | ort_kiralama_suresi | ort_gunluk_ucret |
|---|---|---|---|---|---|
| İstanbul Kadıköy Şubesi | 2026-12-01 | 79 | 562535.00 | 3.30 | 2070.89 |
| Ankara Çankaya Şubesi | 2026-12-01 | 54 | 338425.00 | 2.98 | 2373.15 |
| İzmir Alsancak Şubesi | 2026-12-01 | 55 | 349125.00 | 2.71 | 1878.18 |

**Kontrol:**
- View ve MV iki yönlü `EXCEPT` ile karşılaştırıldı, fark 0 satır.
- Gelir toplamı `kiralama` tablosuyla aynı.
- `REFRESH ... CONCURRENTLY` başarıyla çalıştı.

---

## Güvenlik değerlendirmesi

### security_barrier

`security_barrier`, kullanıcının sorguya eklediği koşulların view'ın kendi koşullarından **önce** çalışmasını engeller. Böyle bir durumda, örneğin bir hata mesajı ya da `RAISE NOTICE` aracılığıyla değer sızdıran bir fonksiyon, gizlenmesi gereken satırları görebilir. Bu seçenek yalnızca view bir güvenlik sınırıysa, yani satır ya da kolon gizliyorsa önemlidir.

- **`v_musteri_maskeli` ve `v_musteri_kiralama_gecmisi`: uygulandı.**
  - Bu iki view, personelin müşteri verisine eriştiği tek yoldur; yani bir güvenlik sınırıdır.
  - Şu an satır süzmezler ve ham kolon içermezler. Kullanıcının koşulları yalnızca maskeli değerleri görebildiği için kesin bir sızıntı yolu yoktur.
  - Yine de ileride bir satır filtresi eklenirse (örneğin pasif müşterileri gizlemek için) açık oluşmasın diye bariyer konmuştur (savunma derinliği).
  - Maliyeti düşüktür: leakproof operatörlü koşullar (`musteri_id = 5` gibi) yine view'ın içine itilir ve indeks kullanılabilir.
- **Diğer view'lar: gerekmiyor.**
  - Bunlar raporlama view'larıdır ve bir şey gizlemezler.
  - Şube bazlı satır güvenliği temel tablolardaki RLS ile sağlanacaktır. RLS politikaları kullanıcı koşullarından önce uygulandığı için ayrıca bariyere gerek yoktur.
  - Bariyer koyulmaması, planlayıcının koşulları serbestçe içeri itmesine izin verir. Bu performans için daha iyidir.

### security_invoker (08'de uygulandı)

PostgreSQL'de view'lar varsayılan olarak **sahibinin** yetkisiyle çalışır. Sahip süper kullanıcı olduğunda temel tablolardaki RLS politikaları atlanır. Bu nedenle `08_roller_yetkiler.sql` iki yaklaşımı birlikte kullanır:

- **Maskeli view'lar sahibin yetkisiyle kalır.** Personele `musteri` tablosunda hiç yetki vermeden maskeli veri sunulabilmesi bu sayede mümkündür.
- **Şube bazlı süzülmesi gereken view'lar `security_invoker = true` yapıldı.** Bunlar `v_aktif_kiralamalar`, `v_geciken_iadeler`, `v_musait_araclar` ve `v_bakimi_yaklasan_araclar`'dır. Böylece RLS sorguyu çalıştıran kullanıcıya göre uygulanır.

Ayrıntılar, karar tablosu ve testler (`security_invoker` kapatılınca `personel_ist`'in tüm şubeleri gördüğünün gösterimi) için bkz. `yetkilendirme.md`.

**Müşteri bilgisi neden `v_musteri_maskeli` üzerinden alınıyor?** `v_aktif_kiralamalar`, `v_geciken_iadeler` ve `v_odeme_ozeti`, müşteri adını ve telefonunu `musteri` tablosundan değil `v_musteri_maskeli` view'ından alır. Bu bilinçli bir seçimdir:

- **Sorun:** Bir invoker view `musteri.telefon` kolonunu okusaydı, personele bu kolonda SELECT yetkisi vermek gerekirdi. O zaman personel `SELECT telefon FROM musteri` yazarak ham telefonu görebilirdi; maskeleme anlamsız kalırdı.
- **Çözüm:** `v_musteri_maskeli` sahibinin yetkisiyle çalıştığı için, onu birleştiren invoker view'ların kullanıcısına `musteri` tablosunda hiçbir yetki gerekmez. Ham kimlik verisine hiçbir yoldan erişilemez.
- **Sıra:** Bu yüzden `v_musteri_maskeli` dosyada ilk tanımlanan view'dır.
