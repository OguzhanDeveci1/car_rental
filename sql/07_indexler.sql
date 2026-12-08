-- =============================================================
-- Araç Kiralama Sistemi — Index'ler
-- Performans için indeksler (CREATE INDEX).
-- Veritabanı: PostgreSQL
-- =============================================================
--
-- İster 5 : Sorgu performansı stratejileri — B-tree, composite ve partial
--           index. Önce/sonra ölçümleri: perf/olcum.sh, sonuçlar
--           perf/sonuclar/, rapor docs/performans.md.
--           Sorgu harfleri (a–f) perf/sorgular.sql'deki sorgulardır.
--
-- Adlandırma: ix_<tablo>_<kolonlar>[_<koşul>]
--
-- Zaten var olan index'ler (burada TEKRAR OLUŞTURULMAZ):
--   * Her PRIMARY KEY ve UNIQUE kısıtı kendi B-tree index'ini oluşturur
--     (02): pk_* (9 adet), uq_arac_plaka, uq_musteri_tc_no,
--     uq_musteri_email, uq_musteri_ehliyet_no, uq_sube_ad, uq_marka_ad,
--     uq_model_marka_ad, uq_personel_db_kullanici.
--     → (b) tc_no ile müşteri ve (c) plaka ile araç araması bu index'leri
--       kullanır; ayrıca index gerekmez.
--     → uq_model_marka_ad (marka_id, ad) bileşik olduğu için sol öneki
--       marka_id, model.marka_id FK'si için de index görevi görür.
--   * EXCLUDE kısıtı (02) bir GiST index'i oluşturur:
--     ex_kiralama_arac_tarih_cakismasi (arac_id, daterange(baslangic, bitis))
--     WHERE durum <> 'iptal'.
--     → (a)'daki tarih çakışması kontrolü (&&) ve fn_arac_musait_mi bunu
--       kullanır. Kısmi (partial) olduğu için yalnızca sorgu da
--       durum <> 'iptal' koşulunu içeriyorsa kullanılabilir.
--   * mv_sube_aylik_gelir üzerindeki uq_mv_sube_aylik_gelir (05).
--
-- Index'in maliyeti:
--   Her index, tablodaki her INSERT'te (ve index'li kolonu değiştiren ya da
--   HOT güncellemeye sığmayan her UPDATE'te) ayrıca güncellenir, diskte yer
--   kaplar ve VACUUM'un işini artırır. Bu yüzden yalnızca bir sorguya ya da
--   FK kontrolüne hizmet eden index'ler eklendi. Ölçülen yazma maliyeti
--   docs/performans.md'dedir.
--
-- Bilinçli olarak EKLENMEYEN index'ler:
--   * kiralama(arac_id) tek başına: ix_kiralama_arac_baslangic'in sol öneki
--     arac_id olduğu için aynı işi görür; ikinci bir index yalnızca yazma
--     maliyeti olurdu.
--   * kiralama(durum): yalnızca 3 değer var, ~%97'si 'tamamlandi'. Seçiciliği
--     düşük; seyrek değer ('aktif') için partial index daha küçük ve iyidir.
--   * kiralama(baslangic) (aylık gelir raporu için): rapor tüm kiralamaları
--     topladığı için index kullanılmaz; çözüm materialized view'dır (05).
-- =============================================================


-- =============================================================
-- 1) FK kolonları — B-tree
-- PostgreSQL FK tanımlandığında referans veren (çocuk) kolona otomatik
-- index açmaz; yalnızca referans verilen PK/UNIQUE'in index'i vardır.
-- Index yoksa:
--   - çocuk satırları arayan JOIN'ler tüm tabloyu tarar,
--   - üst tablodan satır silinirken / PK güncellenirken ON DELETE RESTRICT
--     kontrolü her satır için çocuk tabloyu baştan sona tarar.
-- =============================================================

-- (b) Müşterinin kiralama geçmişi: WHERE k.musteri_id = ?
--     v_musteri_kiralama_gecmisi de müşteri bazında toplar.
CREATE INDEX ix_kiralama_musteri_id ON kiralama (musteri_id);

-- Personel bazlı kiralama raporları ve personel silme kontrolü
-- (fk_kiralama_personel). Ölçülen 6 sorgudan hiçbiri kullanmaz; FK kuralı
-- gereği eklendi. Personel sayısı az (29) olduğu için seçiciliği düşüktür;
-- bu yüzden planlayıcı rapor sorgularında çoğu zaman tablo taramasını seçer.
CREATE INDEX ix_kiralama_personel_id ON kiralama (personel_id);

-- (b) Kiralama başına ödenen tutar: WHERE o.kiralama_id = ?
--     v_odeme_ozeti ve sp_arac_iade (kalan bakiye) de kullanır.
CREATE INDEX ix_odeme_kiralama_id ON odeme (kiralama_id);

-- Aracın son bakımı: v_bakimi_yaklasan_araclar, sp_arac_iade (Kural 9).
CREATE INDEX ix_bakim_arac_id ON bakim (arac_id);

-- arac tablosu 200 satırdır (tek sayfa); bu boyutta planlayıcı her zaman
-- tabloyu tarar ve bu iki index sorgularda kullanılmaz. FK kuralı ve
-- filonun büyümesi için eklenmiştir (model/şube silme kontrolü, şube
-- bazlı araç listeleri).
CREATE INDEX ix_arac_model_id ON arac (model_id);
CREATE INDEX ix_arac_sube_id  ON arac (sube_id);


-- =============================================================
-- 2) Composite (bileşik) index
-- =============================================================

-- (c) Plakaya göre aracın tüm kiralamaları, yeniden eskiye:
--     WHERE k.arac_id = ? ORDER BY k.baslangic DESC
--     arac_id eşitlikle süzülür, kayıtlar index'te zaten baslangic DESC
--     sırasında durduğu için ayrı bir Sort adımı gerekmez.
--     Sol öneki (arac_id) sayesinde kiralama.arac_id FK'si için de index
--     görevi görür (araç silme kontrolü, JOIN'ler).
--     EXCLUDE'un GiST index'i bu sorguda kullanılamaz: kısmidir
--     (durum <> 'iptal') ve sıralama vermez.
CREATE INDEX ix_kiralama_arac_baslangic ON kiralama (arac_id, baslangic DESC);


-- =============================================================
-- 3) Partial (kısmi) index'ler
-- Yalnızca WHERE koşulunu sağlayan satırları içerir: daha küçüktür,
-- koşul dışındaki satırlar değiştiğinde güncellenmez. Sorgu, index'in
-- WHERE koşulunu içeriyorsa (ya da ondan çıkarılabiliyorsa) kullanılır.
-- =============================================================

-- (d) Geciken iadeler: WHERE durum = 'aktif' AND bitis < current_date
--     50.000 kiralamanın yalnızca ~120'si aktiftir. Index yalnızca bu
--     satırları tutar; tamamlanmış kiralamalar index'e hiç girmez.
--     v_aktif_kiralamalar ve fn_arac_musait_mi'nin gecikme kontrolü de
--     durum = 'aktif' ile süzer.
CREATE INDEX ix_kiralama_bitis_aktif ON kiralama (bitis) WHERE durum = 'aktif';

-- (a) Şube + segment için müsait araç arama:
--     WHERE a.sube_id = ? AND a.durum = 'musait' (+ model üzerinden segment)
--     Yalnızca müsait araçları içerir. arac tablosu bugün 200 satır
--     olduğundan bu ölçekte kullanılmaz (bkz. docs/performans.md); filo
--     büyüdüğünde şube aramasını doğrudan müsait araçlara indirir.
CREATE INDEX ix_arac_sube_model_musait ON arac (sube_id, model_id) WHERE durum = 'musait';


-- =============================================================
-- 4) Zaman aralığı
-- =============================================================

-- (f) Son 30 günün ödemeleri: WHERE odeme_zamani >= now() - '30 days'
--     ~67.000 ödemenin ~%2'si son 30 gündedir; aralık taraması bunları
--     doğrudan bulur.
--     Alternatif — BRIN: Ödemeler zaman sırasıyla eklendiği için tablo
--     fiziksel olarak odeme_zamani'na göre sıralıdır (pg_stats korelasyonu
--     ≈ 1,0). Bu durumda sayfa aralığı başına yalnızca min/max tutan bir
--     BRIN index'i, B-tree'nin yüzde birinden küçük boyutla benzer bir
--     aralık taraması sağlar. Bugünkü boyutta (~67.000 satır) B-tree
--     yeterlidir; odeme tablosu milyonlarca satıra çıkarsa BRIN düşünülmeli.
CREATE INDEX ix_odeme_odeme_zamani ON odeme (odeme_zamani);


-- =============================================================
-- İstatistikler
-- Planlayıcı, index'i kullanıp kullanmayacağına tablo istatistiklerine
-- bakarak karar verir. Toplu veri yüklemesinden (03) sonra istatistikleri
-- autovacuum'u beklemeden güncelle.
-- =============================================================
ANALYZE kiralama;
ANALYZE odeme;
ANALYZE bakim;
ANALYZE arac;
