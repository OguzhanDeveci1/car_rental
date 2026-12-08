# Sorgu Performansı — Index ve Materialized View Ölçümleri

Ders isteri 5: index, partial index, composite index, materialized view; EXPLAIN ANALYZE ile önce/sonra ölçümü.

| Dosya | İçerik |
|---|---|
| `sql/07_indexler.sql` | 10 index; her birinin hangi sorguya hizmet ettiği yorumda |
| `perf/sorgular.sql` | Ölçülen 6 kritik sorgu (e iki parçalı) + 2 yazma testi |
| `perf/olcum.sh` | Önce/sonra ölçüm betiği |
| `perf/sonuclar/once/`, `perf/sonuclar/sonra/` | Her sorgunun planı (ortanca çalıştırma) ve `sureler.csv` |
| `perf/sonuclar/ozet.md` | Betiğin ürettiği özet tablo |

## 1. Yöntem

- **Veri:** 03'ün test verisi. 50.561 kiralama, 66.893 ödeme, 10.000 müşteri, 200 araç. Tablolar küçüktür (kiralama 5,4 MB, odeme 4,6 MB); tamamı `shared_buffers`'a (128 MB) sığar. Ölçümlerde diskten okuma yoktur, bütün okumalar `shared hit`'tir.
- **Akış (`perf/olcum.sh`):**
  1. 07'nin index'leri silinir, `VACUUM ANALYZE` çalışır.
  2. Her sorgu `EXPLAIN (ANALYZE, BUFFERS)` ile 5 kez çalıştırılır → `once/`.
  3. `sql/07_indexler.sql` çalıştırılır (index'ler ve `ANALYZE`), ardından `VACUUM ANALYZE`.
  4. Aynı sorgular yeniden ölçülür → `sonra/`.
- **Süre:** 5 çalıştırmanın `Execution Time` ortancası alınır. İlk çalıştırmadaki ısınma etkisi ve tekil sapmalar böylece sonuca girmez. Kaydedilen plan, ortanca süreyi veren çalıştırmanın planıdır.
- **Buffer:** Kök düğümün eriştiği 8 kB'lık sayfa sayısı (`shared hit + read`). Makinenin o anki yükünden bağımsız olduğu için süreden daha kararlı bir ölçüttür.
- **İzolasyon:** Her çalıştırma `BEGIN … ROLLBACK` içindedir. Yazma testlerinden sonra `VACUUM` çalışır.
- **Ölçüm tuzağı:** İlk denemede yazma testleri ROLLBACK edildiği halde tablolarda ölü satır bıraktı. "Sonra" aşamasındaki okumalar bu şişmiş tabloyu taradı: aynı plandaki `e1` sorgusu 1.116 yerine 2.246 sayfa okudu. Betiğe `VACUUM` eklendi ve ölçüm sıfırdan kurulmuş veritabanında tekrarlandı. Aşağıdaki sonuçlar bu temiz ölçümdür.

Tekrar üretmek için:

```bash
./kur.sh && ./perf/olcum.sh      # ~40 sn
```

## 2. Sonuçlar

| Sorgu | Index öncesi (ms) | Index sonrası (ms) | Hızlanma | Buffer önce → sonra | Plan değişimi |
|---|---:|---:|---:|---:|---|
| (a) Şube + tarih + segment için müsait araç | 0,186 | 0,190 | 1,0× | 21 → 21 | Değişmedi. `arac` Seq Scan; çakışma kontrolü zaten EXCLUDE'un GiST index'ini kullanıyor |
| (b) TC no ile müşterinin kiralama geçmişi | 90,499 | 0,322 | **281×** | 13.924 → 188 | `kiralama` Seq Scan → Bitmap Index Scan (`ix_kiralama_musteri_id`); `odeme` 23 × Seq Scan → Index Scan (`ix_odeme_kiralama_id`) |
| (c) Plakaya göre aracın kiralamaları | 7,564 | 0,472 | **16×** | 676 → 310 | `kiralama` Seq Scan + Hash Join → Nested Loop + Bitmap Heap Scan (`ix_kiralama_arac_baslangic`) |
| (d) Geciken iadeler (`v_geciken_iadeler`) | 42,937 | 36,234 | 1,2× | 890 → 236 | `kiralama` Seq Scan → Index Scan (`ix_kiralama_bitis_aktif`, partial). Süre maskeleme view'ında geçiyor (bkz. 4.2) |
| (e1) Aylık gelir — normal view | 93,711 | 94,394 | 1,0× | 1.107 → 1.107 | Değişmedi (tüm tabloyu toplar) |
| (e2) Aylık gelir — materialized view | 0,093 | 0,086 | 1,1× | 3 → 3 | Değişmedi. e1'e göre **~1.000×** hızlı (bkz. 5) |
| (f) Son 30 günün ödemeleri, yönteme göre | 11,111 | 0,853 | **13×** | 574 → 751 | `odeme` Seq Scan → Index Scan (`ix_odeme_odeme_zamani`) |

Hızlanma = önce / sonra. Yazma testleri (w1, w2) için bkz. bölüm 7.

## 3. En çarpıcı iki sorgu: planlar

### 3.1 (b) Müşterinin kiralama geçmişi — 90,5 ms → 0,32 ms (281×)

**Önce** (kısaltılmış):

```
Sort  (actual time=90.439..90.448 rows=23)                       Buffers: shared hit=13924
  ->  Nested Loop Left Join  (actual time=11.502..90.405 rows=23)
        ->  ... Hash Join  (Hash Cond: k.musteri_id = m.musteri_id)  (actual time=0.084..7.786 rows=23)
              ->  Seq Scan on kiralama k  (rows=50561)              Buffers: shared hit=671
              ->  Index Scan using uq_musteri_tc_no on musteri m  (rows=1)
        ->  Aggregate  (actual time=3.573..3.574 rows=1 loops=23)
              ->  Seq Scan on odeme od  (actual time=1.489..3.566 rows=1 loops=23)
                    Filter: (kiralama_id = k.kiralama_id)
                    Rows Removed by Filter: 66892                   Buffers: shared hit=13202
Execution Time: 90.499 ms
```

**Sonra** (kısaltılmış):

```
Sort  (actual time=0.270..0.274 rows=23)                          Buffers: shared hit=188
  ->  Nested Loop Left Join  (actual time=0.051..0.259 rows=23)
        ->  Nested Loop ...
              ->  Index Scan using uq_musteri_tc_no on musteri m  (rows=1)
              ->  Bitmap Heap Scan on kiralama k  (rows=23)        Heap Blocks: exact=23
                    ->  Bitmap Index Scan on ix_kiralama_musteri_id  (Index Cond: musteri_id = m.musteri_id)
        ->  Aggregate  (loops=23)
              ->  Index Scan using ix_odeme_kiralama_id on odeme od  (actual time=0.002..0.003 rows=1 loops=23)
                    Index Cond: (kiralama_id = k.kiralama_id)       Buffers: shared hit=67
Execution Time: 0.322 ms
```

**Fark:**
- Müşteri, iki durumda da `tc_no`'nun UNIQUE index'iyle 1 satır olarak bulunuyor.
- **Önce:** Müşterinin 23 kiralamasını bulmak için `kiralama`'nın 50.561 satırı tarandı. Asıl maliyet ödemelerdeydi: her kiralama için (`loops=23`) `odeme`'nin 66.893 satırı baştan sona tarandı. Toplam ~1,5 milyon satır incelendi, 13.202 sayfaya erişildi.
- **Sonra:** FK index'leri (`musteri_id`, `kiralama_id`) sayesinde yalnızca ilgili 23 kiralama ve 23 ödeme okunuyor; toplam 188 sayfa.
- Bu sorgu, PostgreSQL'in FK kolonlarına otomatik index açmamasının bedelini en açık gösteren örnek. Döngü içinde (LATERAL / nested loop) tekrarlanan Seq Scan, tablo büyüdükçe doğrusal değil, çarpımsal büyür.

### 3.2 (c) Plakaya göre aracın kiralamaları — 7,6 ms → 0,47 ms (16×)

**Önce:**

```
Sort  (Sort Key: k.baslangic DESC)  (actual time=7.512..7.530 rows=334)    Buffers: shared hit=676
  ->  Hash Join  (Hash Cond: k.arac_id = a.arac_id)
        ->  Seq Scan on kiralama k  (actual time=0.004..3.241 rows=50561)   Buffers: shared hit=671
        ->  Hash -> Seq Scan on arac a  (Filter: plaka = '61 GN 514', Rows Removed by Filter: 199)
Execution Time: 7.564 ms
```

**Sonra:**

```
Sort  (Sort Key: k.baslangic DESC)  (actual time=0.426..0.443 rows=334)    Buffers: shared hit=310
  ->  Nested Loop
        ->  Seq Scan on arac a  (Filter: plaka = '61 GN 514')
        ->  Bitmap Heap Scan on kiralama k  (rows=334)  Heap Blocks: exact=306
              ->  Bitmap Index Scan on ix_kiralama_arac_baslangic  (Index Cond: arac_id = a.arac_id)  Buffers: shared hit=2
Execution Time: 0.472 ms
```

**Fark:**
- **Önce:** Tüm kiralama tablosu okunup hash join ile aracın 334 kiralaması ayıklandı.
- **Sonra:** Composite index'in ilk kolonu (`arac_id`) ile yalnızca bu 334 satırın yeri bulunuyor (2 index sayfası) ve 306 tablo sayfası okunuyor.
- **Dürüst not — sıralama avantajı bu sorguda kullanılmadı:** Plan hâlâ bir `Sort` içeriyor. Aracın kiralamaları tabloya dağınık yerleşmiş (`arac_id` korelasyonu ≈ 0,006). Tüm satırlar istendiğinde planlayıcı, sayfaları fiziksel sırayla okuyan Bitmap Heap Scan'i seçiyor; bitmap tarama sıra korumadığı için sıralama ayrıca yapılıyor.
- **İndex'in ikinci kolonu (`baslangic DESC`) ne zaman işe yarar:** Az satır istendiğinde. Araç detay ekranındaki "son 10 kiralama" sorgusu `WHERE arac_id = 198 ORDER BY baslangic DESC LIMIT 10` için plan şöyle oluyor:

  ```
  Limit  (actual time=0.014..0.024 rows=10)                    Buffers: shared hit=12
    ->  Index Scan using ix_kiralama_arac_baslangic on kiralama k
          Index Cond: (arac_id = 198)
  Execution Time: 0.035 ms
  ```

  Sort adımı yok, index sırayla okunup 10. satırda duruluyor. Aynı sorgu plaka üzerinden JOIN ile yazıldığında planlayıcı yine bitmap + top-N sort seçti (0,58 ms). Ön yüz aracı `arac_id` ile sorgularsa composite index tam verimle çalışır.

## 4. Beklenen etkiyi göstermeyen index'ler ve nedenleri

### 4.1 (a) Müsait araç arama — fark yok (0,19 ms → 0,19 ms)

- `ix_arac_sube_model_musait` (partial) ve `ix_arac_sube_id` kullanılmadı. `arac` tablosu 200 satır, yani **2 sayfa**. Tabloyu baştan sona okumak, index'e girip tabloya geri dönmekten ucuzdur; planlayıcı doğru olarak Seq Scan'i seçiyor.
- Sorgunun pahalı kısmı her aday araç için yapılan tarih çakışması kontrolüdür. Bu kontrol zaten EXCLUDE kısıtının oluşturduğu GiST index'ini (`ex_kiralama_arac_tarih_cakismasi`) kullanıyordu; 07 bu kısmı değiştirmez.
- Bu index'ler filo büyüdüğünde (binlerce araç, çok şube) anlam kazanır. Bugünkü ölçekte faydaları yalnızca FK kontrolleri ve gelecek içindir.

### 4.2 (d) Geciken iadeler — partial index çalışıyor ama toplam süre maskelemede

Partial index kendi işini yapıyor:

| | Önce | Sonra |
|---|---|---|
| `kiralama` erişimi | `Seq Scan on kiralama`, 50.540 satır elendi, 5,8 ms, 671 sayfa | `Index Scan using ix_kiralama_bitis_aktif`, 21 satır, **0,02 ms**, 17 sayfa |
| Index boyutu | — | 16 kB (yalnızca 120 aktif kiralama; tam bir `bitis` index'i yaklaşık 1 MB olurdu) |

Toplam süre buna rağmen 43 ms'den yalnızca 36 ms'ye indi. Sonraki planda 36,2 ms'nin ~35,7 ms'si tek bir düğümde geçiyor:

```
->  Hash  (actual time=38.131..38.132 rows=10000)
      ->  Subquery Scan on mu  (actual time=0.028..35.690 rows=10000)
            ->  Seq Scan on musteri m  (actual time=0.028..34.342 rows=10000)
```

Neden şu: `v_geciken_iadeler` müşteri adını ve telefonunu `v_musteri_maskeli` üzerinden alır (05'teki güvenlik kararı). `v_musteri_maskeli` bir `security_barrier` view'dır ve planlayıcı onu dış sorguyla birleştiremez (flatten etmez). Bu yüzden 21 gecikmiş kiralama için **10.000 müşterinin tamamı** maskelenir (`fn_maskele_telefon` ve `fn_maskele_email` PL/pgSQL fonksiyonlarıdır), sonra hash join ile 21'i seçilir. `v_musteri_maskeli` tek başına 10.000 satır için ~90 ms sürüyor.

Deney: aynı sorgu ham `musteri` tablosuyla yazılıp maske yalnızca sonuç satırlarına uygulandığında süre **~6 ms**. Darboğaz index değil, maskeli view'ın yapısıdır. Olası çözümler:

1. Maskeleme fonksiyonlarını LANGUAGE sql ile yazmak. Böylece planlayıcı bunları satır içine açabilir (inline) ve satır başı maliyet düşer; ancak 10.000 satırın tamamı yine işlenir.
2. Gecikme ve aktif kiralama view'larında maskeli view yerine `musteri`'ye doğrudan JOIN yapıp maskeyi çıktı kolonunda uygulamak. Bu view'lar 08'de `security_invoker = true` olacağı için o durumda rollere `musteri` üzerinde kolon düzeyinde yetki gerekir. Yetkilendirme tasarımındaki (`docs/yetkilendirme.md`) "hiçbir role `musteri` yetkisi verilmez" kararıyla çelişir.
3. View'ı SECURITY DEFINER bir set-returning fonksiyona çevirmek.

**Karar (08):** Hiçbiri uygulanmadı; güvenlik tercih edildi. Seçenek 2, "yönetici dışında hiçbir role `musteri` tablosunda yetki verilmez" kuralını bozacağı için reddedildi. Seçenek 3, `security_invoker` view'larda RLS'in sorgulayan kullanıcıya göre çalışmasını kaybettirirdi. Bugünkü ölçekte ~35 ms'lik maliyet ön yüzde fark edilmez (`/geciken-iadeler` sayfası). Müşteri sayısı yüz binlere çıkarsa önce seçenek 1 (inline edilebilen SQL fonksiyonları) denenmelidir.

### 4.3 (e1) Normal view — index fayda veremez

`v_sube_aylik_gelir` iptal edilmemiş tüm kiralamaları (~49.000 satır) şube ve ay bazında toplar. Satırların %95'inden fazlası gerektiğinde hiçbir index tam taramadan ucuz olmaz; plan iki durumda da aynıdır. Bu tür rapor sorgularının çözümü materialized view'dır (bölüm 5).

### 4.4 (f) Daha hızlı ama daha çok buffer: 574 → 751

Süre 11,1 ms'den 0,85 ms'ye indi ama buffer sayısı arttı. Bu bir çelişki değil:

- **Seq Scan:** 574 sayfanın her birine bir kez erişir, ama 66.893 satırın hepsini filtreden geçirir.
- **Index Scan:** Yalnızca 1.548 satırı ziyaret eder. Bu satırlar yalnızca **27 farklı tablo sayfasında** durur. Index sırası ile sayfa içi sıra birebir örtüşmediği için aynı sayfalara tekrar tekrar uğranır; her uğrama bir "buffer hit" sayılır.

Yani buffer sayısı erişim sayısıdır, farklı sayfa sayısı değildir. Önbellekteki bir sayfaya tekrar erişmek ucuz olduğu için süre ~13 kat düşer.

### 4.5 Ölçülen sorgularda kullanılmayan index'ler

`ix_kiralama_personel_id`, `ix_bakim_arac_id`, `ix_arac_model_id` ve `ix_arac_sube_id` bu 6 sorgunun hiçbirinde kullanılmadı. Görev ve gerekçeleri şunlar:

- **FK kontrolü:** Örneğin bir personel silinmek istendiğinde `ON DELETE RESTRICT`, `kiralama`'da o personelin kaydı olup olmadığını arar; index yoksa tüm tabloyu tarar.
- **Başka nesneler:**
  - `ix_bakim_arac_id`: `v_bakimi_yaklasan_araclar` ve `sp_arac_iade`.
  - `ix_kiralama_personel_id`: personel bazlı raporlar.

## 5. Normal view ve materialized view

| | `v_sube_aylik_gelir` (view) | `mv_sube_aylik_gelir` (MV) |
|---|---:|---:|
| Ortanca süre | 93,7 ms | 0,093 ms |
| Okunan sayfa | 1.107 | 3 |
| Plan | 3 tabloda Seq Scan + Hash Join + HashAggregate (~49.000 satır) | 222 satırlık hazır sonuçta Seq Scan + Sort |
| Veri güncelliği | Her zaman güncel | Son REFRESH anındaki hali |

Materialized view, rapor sorgusunu **~1.000 kat** hızlandırıyor. Bedeli verinin bayatlaması ve yenileme maliyetidir:

| Yenileme | Ölçülen süre (3 deneme) | Kilit |
|---|---|---|
| `REFRESH MATERIALIZED VIEW` | 86–104 ms | `ACCESS EXCLUSIVE`: yenileme süresince MV'yi okuyan sorgular da bekler |
| `REFRESH MATERIALIZED VIEW CONCURRENTLY` | 87–105 ms | `EXCLUSIVE`: okumalar devam eder, yalnızca eşzamanlı ikinci bir yenileme bekler |

**Neden CONCURRENTLY:**
- Normal REFRESH, MV'yi boşaltıp yeniden doldurur ve bu sürede okumaları kilitler. Ön yüzde rapor ekranını açan muhasebeci yenileme bitene kadar bekler.
- CONCURRENTLY yeni sonucu geçici bir tabloda hesaplar, eskisiyle satır satır karşılaştırır ve yalnızca farkları uygular. Okuyucular bu sırada eski sonucu görmeye devam eder.
- Satırları eşleştirebilmek için MV'de en az bir UNIQUE index gerekir: `uq_mv_sube_aylik_gelir (sube_id, ay)` (05).
- Bedeli: fark hesabı yüzünden çok sayıda satır değiştiğinde normal REFRESH'ten yavaştır, ve hiç doldurulmamış (`WITH NO DATA`) bir MV'de kullanılamaz. Bu boyutta iki yöntem arasında süre farkı ölçülemeyecek kadar küçüktür.

**Önerilen strateji:**
- Rapor geçmiş ayları gösterir ve ay içindeki değişiklikler gün içinde kritik değildir. Bu yüzden **her gece** (ör. 03:00) `REFRESH MATERIALIZED VIEW CONCURRENTLY mv_sube_aylik_gelir;` çalıştırılır (zamanlama `pg_cron` ya da işletim sisteminin zamanlayıcısıyla).
- Ay kapanışı gibi anlarda yönetici aynı komutu elle çalıştırabilir.
- Her iade sonrasında tetikleyiciyle yenilemek önerilmez: her iade ~90 ms'lik tam bir yeniden hesaplama başlatır ve eşzamanlı iadeler yenileme kilidinde sıraya girer.
- Güncel rakam gereken nadir durumlarda normal view (`v_sube_aylik_gelir`) kullanılabilir. İki nesne aynı tanımı paylaştığı için sonuçları tutarlıdır.

## 6. Kullanılan stratejilerin özeti

| Strateji | Nesne | Ne işe yaradı |
|---|---|---|
| **B-tree (FK kolonları)** | `ix_kiralama_musteri_id`, `ix_odeme_kiralama_id`, `ix_kiralama_personel_id`, `ix_bakim_arac_id`, `ix_arac_model_id`, `ix_arac_sube_id` | PostgreSQL FK'nin çocuk kolonuna index açmaz. (b) sorgusu 281× hızlandı; FK silme kontrolleri tablo taramasından kurtuldu |
| **B-tree (aralık)** | `ix_odeme_odeme_zamani` | (f) son 30 gün sorgusu 13×. Tablo zamana göre sıralı olduğundan (korelasyon ≈ 1) çok büyük tabloda BRIN alternatif olabilir |
| **Composite** | `ix_kiralama_arac_baslangic (arac_id, baslangic DESC)` | (c) 16×; "son N kiralama" sorgusunda Sort'suz Index Scan. Sol öneki `kiralama.arac_id` FK'si için ayrı index ihtiyacını da kaldırır |
| **Partial** | `ix_kiralama_bitis_aktif WHERE durum = 'aktif'`, `ix_arac_sube_model_musait WHERE durum = 'musait'` | Yalnızca 120 aktif kiralamayı tutan 16 kB'lık index; (d)'de kiralama erişimi 5,8 ms → 0,02 ms. Koşul dışı satırlar index'e girmediği için tamamlanmış kiralamaların yazma maliyeti de yoktur |
| **GiST (EXCLUDE)** | `ex_kiralama_arac_tarih_cakismasi` (02) | Kural 1'i korurken (a)'daki ve `fn_arac_musait_mi`'deki tarih çakışması (`&&`) aramasına da hizmet eder; index'ler eklenmeden önce de kullanılıyordu |
| **UNIQUE / PK index'leri** | `uq_musteri_tc_no`, `uq_arac_plaka`, `pk_*` (02) | (b)'de TC no ile, (c)'de plaka ile tek satır arama. 07'de yeniden oluşturulmadı |
| **Materialized view** | `mv_sube_aylik_gelir` + `uq_mv_sube_aylik_gelir` (05) | Rapor 93,7 ms → 0,09 ms; CONCURRENTLY yenileme |
| **ANALYZE / istatistikler** | 07'nin sonu, `olcum.sh` | Planlayıcı seçicilik tahminini istatistiklerden yapar. Toplu yüklemeden sonra ANALYZE çalıştırılmazsa yanlış plan seçilebilir; her ölçüm aşamasından önce `VACUUM ANALYZE` çalıştırıldı |

Bilinçli olarak eklenmeyen index'ler (gerekçeleri `07_indexler.sql` başında):
- `kiralama(arac_id)` tek başına: composite index'in sol öneki aynı işi görür.
- `kiralama(durum)`: seçiciliği düşük; partial index tercih edildi.
- `kiralama(baslangic)`: rapor tüm tabloyu topluyor; çözüm MV.

## 7. Index'lerin yazma maliyeti

Her index, satır eklendiğinde ayrıca güncellenir. Ölçüm için 20.000 satırlık toplu INSERT kullanıldı (`BEGIN … ROLLBACK`, 5 tekrar):

| Test | Etkilenen yeni index'ler | Önce (ms) | Sonra (ms) | Erişilen sayfa önce → sonra |
|---|---|---:|---:|---:|
| `w1` odeme'ye 20.000 satır | `ix_odeme_kiralama_id`, `ix_odeme_odeme_zamani` | 174 (172–182) | 363 (235–471) | 80.705 → 160.947 |
| `w2` kiralama'ya 20.000 satır (`iptal` durumunda) | `ix_kiralama_musteri_id`, `ix_kiralama_personel_id`, `ix_kiralama_arac_baslangic` | 488 (477–495) | 603 (570–807) | 81.409 → 201.427 |

**Değerlendirme:**
- **Erişilen sayfa sayısı** kararlı bir ölçüttür ve index sayısıyla birlikte açıkça artıyor: odeme'de 2 index eklemek sayfa erişimini ikiye, kiralama'da 3 index eklemek ~2,5 katına çıkardı.
- **Süreler** index'li aşamada oynak çıktı. w1'in tekil değerleri 235–471 ms arasında değişti; önceki bir ölçümde ortanca 236 ms'ydi. Yeni index sayfaları ve WAL yazımı bu sapmayı büyütüyor. Kesin oran yerine aralık olarak okunmalı: toplu eklemede index'ler **%25 ile %100 arası** ek maliyet getiriyor.
- **w2 için not:** Satırlar `iptal` durumunda eklendi (EXCLUDE kısıtına takılmamak için). Bu yüzden `ix_kiralama_bitis_aktif` partial index'i ve EXCLUDE'un GiST index'i bu satırlarda hiç güncellenmedi. Bu, partial index'in yazma tarafındaki avantajını da gösteriyor: koşulu sağlamayan satır index'e hiç girmez.
- **Disk:** `kiralama` tablosu 5,4 MB, index'lerinin toplamı (PK ve GiST dahil) 9,1 MB. `odeme` tablosu 4,6 MB, index'leri 6,1 MB.
- **Sistem açısından:** Araç kiralama sistemi okuma ağırlıklıdır. Bir kiralama ya da iade birkaç satır yazar, buna karşılık müşteri, araç ve ödeme sorguları sürekli çalışır. Tek satırlık bir INSERT'te ek maliyet mikrosaniyeler düzeyindedir (bu ölçümde satır ve index başına ~2–5 µs). Bu yüzden eklenen index'ler kabul edilebilir.
- **Yazma yükü artarsa ilk adaylar:** Ölçülen sorgularda kullanılmayan `ix_kiralama_personel_id`, ve 200 satırlık tabloda hiç kullanılmayan `ix_arac_*` index'leri kaldırılabilir. Ancak bu durumda FK silme kontrollerinin tablo taraması yapacağı kabul edilmiş olur.
- **Toplu yükleme:** 03 gibi büyük veri yüklemelerinde önce veriyi yükleyip index'leri sonra oluşturmak daha hızlıdır. Kurulum sırası (03 veri, 07 index) zaten böyledir.
