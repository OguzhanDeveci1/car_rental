-- =============================================================
-- Araç Kiralama Sistemi — Procedure'lar
-- Saklı yordamlar (CREATE PROCEDURE, CALL ile çağrılır).
-- Veritabanı: PostgreSQL
-- =============================================================
--
-- İster 6 : En az 2 stored procedure. Bu dosyada 4 procedure:
--             sp_kiralama_olustur, sp_arac_iade, sp_kiralama_iptal,
--             sp_musteri_ekle
-- Kurallar: 1, 2, 3, 6, 7, 8, 9, 10 (her procedure'ün başında ayrıntılı)
--
-- -------------------------------------------------------------
-- SECURITY DEFINER mı, SECURITY INVOKER mı?  →  SECURITY DEFINER
-- -------------------------------------------------------------
--   * Şube personeli ve uygulama rolü (08) kiralama, odeme ve arac
--     tablolarına doğrudan INSERT/UPDATE yetkisi almayacak. Yazma işlemleri
--     yalnızca bu procedure'ler üzerinden yapılabilecek. Böylece Kural 2, 3,
--     7, 8 ve 10'un kontrolleri atlatılamaz.
--   * SECURITY INVOKER olsaydı procedure çağıranın yetkisiyle çalışırdı.
--     Personele tablo yazma yetkisi vermek gerekirdi; personel de
--     procedure'ü atlayıp tabloya doğrudan INSERT yapabilirdi.
--   * SECURITY DEFINER procedure, sahibinin (kurulumu yapan kullanıcı)
--     yetkisiyle çalışır. Riskleri ve alınan önlemler:
--       - search_path saldırısı: Çağıran, kendi şemasına aynı adlı bir
--         tablo ya da fonksiyon koyup procedure'ü kandırabilir. Bu yüzden
--         her procedure'de SET search_path = public, pg_temp vardır.
--         pg_temp en sona konur; geçici nesneler public'tekilerin önüne
--         geçemez.
--       - Herkesin çalıştırması: PostgreSQL'de yeni bir procedure'ün
--         EXECUTE yetkisi varsayılan olarak PUBLIC'e verilir. Dosya sonunda
--         bu yetki geri alınır; 08'de yalnızca ilgili rollere verilir.
--       - RLS: Sahibin yetkisiyle çalıştığı için 08'de tanımlanacak RLS
--         politikaları procedure içinde uygulanmaz. Bu yüzden şube kontrolü
--         (Kural 7) procedure'lerin içinde ayrıca ve açıkça yapılır.
--       - Kimlik: Procedure içinde current_user procedure'ün sahibidir.
--         Çağıran personel fn_oturum_personeli() ile (session_user) bulunur.
--
-- Kimlik ve şube kontrolü (Kural 7):
--   * Bağlanan kullanıcı bir personel ise (personel.db_kullanici):
--       - rol 'yonetici' → tüm şubelerde işlem yapabilir.
--       - rol 'personel' → yalnızca kendi şubesinin araç/kiralamalarında,
--                          yalnızca kendi adına işlem yapabilir.
--       - rol 'muhasebe' → kiralama oluşturamaz, iade ve iptal yapamaz.
--   * Bağlanan kullanıcı personel değilse (postgres, app_kullanici):
--       ön yüz, oturum açmış personeli p_personel_id ile bildirir. Bu
--       durumda kontroller p_personel_id'nin şubesine göre yapılır.
--
-- Hata kodları (SQLSTATE) — ön yüz bu kodlara göre davranabilir:
--   22004 null_value_not_allowed           : Zorunlu parametre boş
--   22023 invalid_parameter_value          : Geçersiz tarih, ödeme yöntemi, kart
--   P0002 no_data_found                    : Araç / müşteri / personel / kiralama yok
--   42501 insufficient_privilege           : Başka şube ya da yetkisiz personel (Kural 7)
--   23514 check_violation                  : Yaş, ehliyet (Kural 2), km azalması (Kural 8)
--   23P01 exclusion_violation              : Tarih çakışması / iade edilmemiş araç (Kural 1)
--   55000 object_not_in_prerequisite_state : Araç bakımda/pasif (Kural 3),
--                                            kiralama uygun durumda değil
-- =============================================================


-- -------------------------------------------------------------
-- sp_kiralama_olustur
-- Ne yapar : Yeni bir kiralama oluşturur.
-- Parametreler:
--   p_arac_id     — kiralanacak araç
--   p_musteri_id  — müşteri
--   p_personel_id — kiralamayı yapan personel
--   p_baslangic   — teslim günü (bugün ya da ileri bir tarih)
--   p_bitis       — planlanan iade günü (süre = p_bitis - p_baslangic, 1..90)
--   p_kiralama_id — INOUT; çağrıda NULL verilir, oluşan kiralama_id döner
-- Akış:
--   1) Parametre kontrolü; başlangıç geçmişte olamaz.
--   2) Araç, müşteri ve personel var mı?
--   3) Kural 7: personel aracın şubesinde mi? Oturumdaki personel kendi
--      adına mı işlem yapıyor?
--   4) Kural 2: müşteri başlangıç gününde en az 21 yaşında ve ehliyeti
--      en az 2 yıllık mı?
--   5) Araç satırı SELECT ... FOR UPDATE ile kilitlenir (aşağıya bakın).
--   6) Kural 1, 3: fn_arac_musait_mi ile müsaitlik kontrolü. Müsait
--      değilse nedeni (bakım/pasif, iade edilmemiş, çakışma) mesajda
--      ayrıca belirtilir.
--   7) Kural 5, 10: fn_kiralama_ucreti ile toplam ücret hesaplanır;
--      gunluk_ucret ve baslangic_km araçtan kopyalanır, kayıt eklenir.
--   8) Başlangıç bugünse araç 'kirada' yapılır.
--   9) RAISE NOTICE ile özet; p_kiralama_id döner.
--
-- Neden FOR UPDATE: İki personel aynı aracı aynı anda kiralamaya çalışsın.
--   Kilit olmasaydı iki işlem de fn_arac_musait_mi'den TRUE alır ve ikisi
--   de kayıt eklemeye çalışırdı. EXCLUDE kısıtı tarihleri çakışan ikinci
--   kaydı yine reddederdi, ama iki durumu yakalayamazdı:
--   gecikmiş iade (EXCLUDE yalnızca planlanan tarihlere bakar) ve kontrol
--   ile ekleme arasında aracın durumunun değişmesi (ör. bakıma alınması).
--   FOR UPDATE ile aynı araç üzerindeki işlemler sıraya girer: ikinci işlem
--   birincinin COMMIT ya da ROLLBACK yapmasını bekler, sonra güncel veriyle
--   kontrol yapar. Kilit yalnızca o aracın satırındadır; başka araçların
--   kiralanması beklemez. İade ve iptal procedure'leri de aracı aynı
--   şekilde kilitler.
--
-- İster : 6 · Kural 1, 2, 3, 4, 5, 7, 10
-- -------------------------------------------------------------
CREATE PROCEDURE sp_kiralama_olustur(
    p_arac_id      INTEGER,
    p_musteri_id   INTEGER,
    p_personel_id  INTEGER,
    p_baslangic    DATE,
    p_bitis        DATE,
    INOUT p_kiralama_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_arac      arac%ROWTYPE;
    v_musteri   musteri%ROWTYPE;
    v_personel  personel%ROWTYPE;
    v_oturum    personel%ROWTYPE;
    v_plaka     arac.plaka%TYPE;
    v_cakisan   kiralama%ROWTYPE;
    v_gun       INTEGER;
    v_toplam    NUMERIC(10,2);
BEGIN
    -- 1) Parametreler
    IF p_arac_id IS NULL OR p_musteri_id IS NULL OR p_personel_id IS NULL
       OR p_baslangic IS NULL OR p_bitis IS NULL THEN
        RAISE EXCEPTION 'Araç, müşteri, personel, başlangıç ve bitiş tarihi boş bırakılamaz.'
            USING ERRCODE = 'null_value_not_allowed';
    END IF;

    IF p_baslangic < current_date THEN
        RAISE EXCEPTION 'Başlangıç tarihi (%) geçmişte olamaz.', to_char(p_baslangic, 'DD.MM.YYYY')
            USING ERRCODE = 'invalid_parameter_value',
                  HINT    = 'Kiralama bugün ya da ileri bir tarihte başlamalıdır.';
    END IF;

    v_gun := p_bitis - p_baslangic;
    IF v_gun NOT BETWEEN 1 AND 90 THEN
        RAISE EXCEPTION 'Kiralama süresi % gün; süre en az 1, en fazla 90 gün olmalıdır.', v_gun
            USING ERRCODE = 'invalid_parameter_value',
                  HINT    = 'Bitiş tarihi başlangıçtan 1 ile 90 gün sonra olmalıdır.';
    END IF;

    -- 2) Kayıtlar var mı?
    SELECT * INTO v_arac FROM arac WHERE arac_id = p_arac_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Araç bulunamadı (araç no: %).', p_arac_id
            USING ERRCODE = 'no_data_found';
    END IF;

    SELECT * INTO v_musteri FROM musteri WHERE musteri_id = p_musteri_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Müşteri bulunamadı (müşteri no: %).', p_musteri_id
            USING ERRCODE = 'no_data_found';
    END IF;

    SELECT * INTO v_personel FROM personel WHERE personel_id = p_personel_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Personel bulunamadı (personel no: %).', p_personel_id
            USING ERRCODE = 'no_data_found';
    END IF;

    -- 3) Kural 7: yetki ve şube
    v_oturum := fn_oturum_personeli();
    IF v_oturum.personel_id IS NOT NULL THEN
        IF v_oturum.rol = 'muhasebe' THEN
            RAISE EXCEPTION 'Muhasebe personeli kiralama oluşturamaz.'
                USING ERRCODE = 'insufficient_privilege';
        END IF;
        IF v_oturum.rol = 'personel' AND v_oturum.personel_id <> p_personel_id THEN
            RAISE EXCEPTION 'Başka bir personel adına kiralama oluşturamazsınız.'
                USING ERRCODE = 'insufficient_privilege',
                      HINT    = 'Personel parametresi oturum açan personel olmalıdır.';
        END IF;
    END IF;

    IF v_personel.rol = 'muhasebe' THEN
        RAISE EXCEPTION 'Muhasebe personeli (% %) kiralama yapamaz.', v_personel.ad, v_personel.soyad
            USING ERRCODE = 'insufficient_privilege';
    END IF;

    IF v_personel.sube_id <> v_arac.sube_id THEN
        RAISE EXCEPTION 'Personel yalnızca kendi şubesindeki araçları kiralayabilir: % plakalı araç başka bir şubeye ait.',
                        v_arac.plaka
            USING ERRCODE = 'insufficient_privilege',
                  HINT    = 'Kural 7: aracın bulunduğu şubenin personeli işlem yapmalıdır.';
    END IF;

    -- 4) Kural 2: yaş ve ehliyet süresi, kiralamanın başladığı güne göre
    IF v_musteri.dogum_tarihi + INTERVAL '21 years' > p_baslangic THEN
        RAISE EXCEPTION 'Müşteri en az 21 yaşında olmalıdır (kiralama başlangıcında % yaşında).',
                        extract(year FROM age(p_baslangic, v_musteri.dogum_tarihi))::int
            USING ERRCODE = 'check_violation',
                  HINT    = 'Kural 2: 21 yaşından küçük müşteriye araç kiralanamaz.';
    END IF;

    IF v_musteri.ehliyet_tarihi + INTERVAL '2 years' > p_baslangic THEN
        RAISE EXCEPTION 'Müşterinin ehliyeti en az 2 yıllık olmalıdır (ehliyet tarihi: %).',
                        to_char(v_musteri.ehliyet_tarihi, 'DD.MM.YYYY')
            USING ERRCODE = 'check_violation',
                  HINT    = format('Kural 2: müşteri %s tarihinden itibaren kiralama yapabilir.',
                                   to_char(v_musteri.ehliyet_tarihi + INTERVAL '2 years', 'DD.MM.YYYY'));
    END IF;

    -- 5) Aracı kilitle; kilitten sonra güncel satırı yeniden oku
    SELECT * INTO v_arac FROM arac WHERE arac_id = p_arac_id FOR UPDATE;

    -- 6) Kural 1, 3: müsaitlik
    IF NOT fn_arac_musait_mi(p_arac_id, p_baslangic, p_bitis) THEN
        IF v_arac.durum IN ('bakimda', 'pasif') THEN
            RAISE EXCEPTION '% plakalı araç şu anda kiralanamaz (durum: %).',
                            v_arac.plaka, CASE v_arac.durum WHEN 'bakimda' THEN 'bakımda' ELSE 'pasif' END
                USING ERRCODE = 'object_not_in_prerequisite_state',
                      HINT    = 'Kural 3: bakımda ya da pasif araçlar kiralanamaz.';
        END IF;

        SELECT * INTO v_cakisan
        FROM kiralama k
        WHERE k.arac_id = p_arac_id
          AND k.durum = 'aktif'
          AND k.bitis <= current_date
          AND p_bitis > k.baslangic
        LIMIT 1;
        IF FOUND THEN
            RAISE EXCEPTION '% plakalı araç henüz iade edilmedi (planlanan iade: %).',
                            v_arac.plaka, to_char(v_cakisan.bitis, 'DD.MM.YYYY')
                USING ERRCODE = 'exclusion_violation',
                      HINT    = 'Kural 1: araç teslim edilene kadar yeniden kiralanamaz.';
        END IF;

        SELECT * INTO v_cakisan
        FROM kiralama k
        WHERE k.arac_id = p_arac_id
          AND k.durum <> 'iptal'
          AND daterange(k.baslangic, k.bitis, '[)') && daterange(p_baslangic, p_bitis, '[)')
        ORDER BY k.baslangic
        LIMIT 1;
        RAISE EXCEPTION '% plakalı araç seçilen tarihlerde dolu: % – % arasında başka bir kiralaması var.',
                        v_arac.plaka, to_char(v_cakisan.baslangic, 'DD.MM.YYYY'),
                        to_char(v_cakisan.bitis, 'DD.MM.YYYY')
            USING ERRCODE = 'exclusion_violation',
                  HINT    = 'Kural 1: başka bir tarih aralığı ya da başka bir araç seçin.';
    END IF;

    -- 7) Kural 5, 10: ücret ve kayıt
    v_toplam := fn_kiralama_ucreti(p_arac_id, p_baslangic, p_bitis);

    BEGIN
        INSERT INTO kiralama (arac_id, musteri_id, personel_id, baslangic, bitis,
                              baslangic_km, gunluk_ucret, toplam_ucret)
        VALUES (p_arac_id, p_musteri_id, p_personel_id, p_baslangic, p_bitis,
                v_arac.km, v_arac.gunluk_ucret, v_toplam)
        RETURNING kiralama_id INTO p_kiralama_id;
    EXCEPTION WHEN exclusion_violation THEN
        -- Kilit sayesinde buraya düşülmemeli; EXCLUDE son savunma hattıdır.
        RAISE EXCEPTION '% plakalı araç seçilen tarihlerde dolu.', v_arac.plaka
            USING ERRCODE = 'exclusion_violation',
                  HINT    = 'Kural 1: başka bir tarih aralığı ya da başka bir araç seçin.';
    END;

    -- 8) Bugün başlıyorsa araç teslim edilmiştir
    IF p_baslangic = current_date THEN
        UPDATE arac SET durum = 'kirada' WHERE arac_id = p_arac_id;
    END IF;

    -- 9) Özet
    RAISE NOTICE 'Kiralama #% oluşturuldu: % plakalı araç, % – % (% gün), günlük % TL, indirim %%%, toplam % TL.',
                 p_kiralama_id, v_arac.plaka,
                 to_char(p_baslangic, 'DD.MM.YYYY'), to_char(p_bitis, 'DD.MM.YYYY'), v_gun,
                 v_arac.gunluk_ucret, (fn_indirim_orani(v_gun) * 100)::int, v_toplam;
END;
$$;

COMMENT ON PROCEDURE sp_kiralama_olustur(INTEGER, INTEGER, INTEGER, DATE, DATE, INTEGER) IS
'İster 6 · Kural 1, 2, 3, 4, 5, 7, 10: yeni kiralama. Şube, yaş/ehliyet ve müsaitlik kontrolü; aracı FOR UPDATE ile kilitler; ücret ve km araçtan kopyalanır; bugün başlıyorsa araç kirada. Oluşan kiralama_id INOUT parametresiyle döner. SECURITY DEFINER.';


-- -------------------------------------------------------------
-- sp_arac_iade
-- Ne yapar : Aktif bir kiralamayı bugün itibarıyla kapatır.
-- Parametreler:
--   p_kiralama_id   — iade edilen kiralama
--   p_iade_km       — iadedeki kilometre sayacı
--   p_odeme_yontemi — 'nakit' | 'kredi_karti' | 'havale' (kalan bakiye
--                     yoksa kullanılmaz, NULL olabilir)
--   p_kart_son4     — yalnızca kredi kartında, kartın son 4 hanesi
-- Akış:
--   1) Kiralama var mı? FOR UPDATE ile kilitlenir; durumu 'aktif' mi?
--   2) Kural 7: oturumdaki personel kiralamanın şubesinde mi?
--   3) Araç kilitlenir. Kural 8: iade km'si başlangıç km'sinden ve aracın
--      kayıtlı km'sinden az olamaz.
--   4) Kural 6: fn_gecikme_cezasi ile ceza (tarihsel günlük ücretle).
--   5) Kiralama güncellenir: iade_tarihi, iade_km, ceza_tutari, 'tamamlandi'.
--   6) Kalan bakiye (toplam + ceza − ödenen) > 0 ise o tutarda ödeme kaydı.
--   7) Araç km'si güncellenir. Kural 9: son bakımdan bu yana 10.000 km
--      dolduysa araç 'bakimda' yapılır ve NOTICE verilir. Değilse,
--      bugün başlayan başka bir kiralaması varsa 'kirada', yoksa 'musait'.
--
-- İster : 6 · Kural 6, 7, 8, 9, 10
-- -------------------------------------------------------------
CREATE PROCEDURE sp_arac_iade(
    p_kiralama_id   INTEGER,
    p_iade_km       INTEGER,
    p_odeme_yontemi TEXT,
    p_kart_son4     TEXT DEFAULT NULL
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_kiralama   kiralama%ROWTYPE;
    v_arac       arac%ROWTYPE;
    v_oturum     personel%ROWTYPE;
    v_ceza       NUMERIC(10,2);
    v_odenen     NUMERIC(12,2);
    v_bakiye     NUMERIC(12,2);
    v_son_bakim  INTEGER;
    v_yeni_durum arac.durum%TYPE;
BEGIN
    IF p_kiralama_id IS NULL OR p_iade_km IS NULL THEN
        RAISE EXCEPTION 'Kiralama ve iade kilometresi boş bırakılamaz.'
            USING ERRCODE = 'null_value_not_allowed';
    END IF;

    -- 1) Kiralama ve durumu
    SELECT * INTO v_kiralama FROM kiralama WHERE kiralama_id = p_kiralama_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Kiralama bulunamadı (kiralama no: %).', p_kiralama_id
            USING ERRCODE = 'no_data_found';
    END IF;

    IF v_kiralama.durum = 'tamamlandi' THEN
        RAISE EXCEPTION 'Kiralama #% zaten tamamlanmış (iade tarihi: %).',
                        p_kiralama_id, to_char(v_kiralama.iade_tarihi, 'DD.MM.YYYY')
            USING ERRCODE = 'object_not_in_prerequisite_state',
                  HINT    = 'Yalnızca aktif kiralamalar iade alınabilir.';
    ELSIF v_kiralama.durum = 'iptal' THEN
        RAISE EXCEPTION 'Kiralama #% iptal edilmiş; iade alınamaz.', p_kiralama_id
            USING ERRCODE = 'object_not_in_prerequisite_state',
                  HINT    = 'Yalnızca aktif kiralamalar iade alınabilir.';
    END IF;

    IF v_kiralama.baslangic > current_date THEN
        RAISE EXCEPTION 'Kiralama #% henüz başlamadı (başlangıç: %); iade alınamaz.',
                        p_kiralama_id, to_char(v_kiralama.baslangic, 'DD.MM.YYYY')
            USING ERRCODE = 'object_not_in_prerequisite_state',
                  HINT    = 'Başlamamış bir kiralama sp_kiralama_iptal ile iptal edilebilir.';
    END IF;

    -- 2) Kural 7 (araç kilitlenerek okunur; 3. adımda da kullanılır)
    SELECT * INTO v_arac FROM arac WHERE arac_id = v_kiralama.arac_id FOR UPDATE;

    v_oturum := fn_oturum_personeli();
    IF v_oturum.personel_id IS NOT NULL THEN
        IF v_oturum.rol = 'muhasebe' THEN
            RAISE EXCEPTION 'Muhasebe personeli iade alamaz.'
                USING ERRCODE = 'insufficient_privilege';
        END IF;
        IF v_oturum.rol <> 'yonetici' AND v_oturum.sube_id <> v_arac.sube_id THEN
            RAISE EXCEPTION 'Kiralama #% başka bir şubeye ait; yalnızca kendi şubenizin kiralamalarında işlem yapabilirsiniz.',
                            p_kiralama_id
                USING ERRCODE = 'insufficient_privilege',
                      HINT    = 'Kural 7.';
        END IF;
    END IF;

    -- 3) Kural 8: km azalamaz
    IF p_iade_km < v_kiralama.baslangic_km THEN
        RAISE EXCEPTION 'İade kilometresi (%) başlangıç kilometresinden (%) az olamaz.',
                        p_iade_km, v_kiralama.baslangic_km
            USING ERRCODE = 'check_violation',
                  HINT    = 'Kural 8: araç kilometresi azalamaz.';
    END IF;
    IF p_iade_km < v_arac.km THEN
        RAISE EXCEPTION 'İade kilometresi (%) aracın kayıtlı kilometresinden (%) az olamaz.',
                        p_iade_km, v_arac.km
            USING ERRCODE = 'check_violation',
                  HINT    = 'Kural 8: araç kilometresi azalamaz.';
    END IF;

    -- 4) Kural 6: ceza
    v_ceza := fn_gecikme_cezasi(p_kiralama_id, current_date);

    -- 5) Kiralamayı kapat
    UPDATE kiralama
    SET iade_tarihi = current_date,
        iade_km     = p_iade_km,
        ceza_tutari = v_ceza,
        durum       = 'tamamlandi'
    WHERE kiralama_id = p_kiralama_id;

    -- 6) Kalan bakiye kadar ödeme
    SELECT COALESCE(sum(tutar), 0) INTO v_odenen FROM odeme WHERE kiralama_id = p_kiralama_id;
    v_bakiye := v_kiralama.toplam_ucret + v_ceza - v_odenen;

    IF v_bakiye > 0 THEN
        IF p_odeme_yontemi IS NULL OR p_odeme_yontemi NOT IN ('nakit', 'kredi_karti', 'havale') THEN
            RAISE EXCEPTION 'Geçersiz ödeme yöntemi: %.', COALESCE(p_odeme_yontemi, '(boş)')
                USING ERRCODE = 'invalid_parameter_value',
                      HINT    = 'Ödeme yöntemi nakit, kredi_karti ya da havale olmalıdır.';
        END IF;
        IF p_odeme_yontemi = 'kredi_karti' AND (p_kart_son4 IS NULL OR p_kart_son4 !~ '^[0-9]{4}$') THEN
            RAISE EXCEPTION 'Kredi kartı ödemesinde kartın son 4 hanesi girilmelidir.'
                USING ERRCODE = 'invalid_parameter_value',
                      HINT    = 'Örnek: 1234';
        END IF;

        INSERT INTO odeme (kiralama_id, tutar, yontem, kart_son4)
        VALUES (p_kiralama_id, v_bakiye, p_odeme_yontemi,
                CASE WHEN p_odeme_yontemi = 'kredi_karti' THEN p_kart_son4 END);
    END IF;

    -- 7) Araç: km ve durum (Kural 9)
    SELECT COALESCE(max(bakim_km), 0) INTO v_son_bakim FROM bakim WHERE arac_id = v_arac.arac_id;

    IF p_iade_km - v_son_bakim >= 10000 THEN
        v_yeni_durum := 'bakimda';
    ELSIF EXISTS (SELECT 1 FROM kiralama k
                  WHERE k.arac_id = v_arac.arac_id
                    AND k.kiralama_id <> p_kiralama_id
                    AND k.durum = 'aktif'
                    AND k.baslangic <= current_date) THEN
        v_yeni_durum := 'kirada';
    ELSE
        v_yeni_durum := 'musait';
    END IF;

    -- Pasif araç (filodan çıkarılmış) pasif kalır.
    UPDATE arac
    SET km    = p_iade_km,
        durum = CASE WHEN durum = 'pasif' THEN 'pasif' ELSE v_yeni_durum END
    WHERE arac_id = v_arac.arac_id;

    RAISE NOTICE 'Kiralama #% tamamlandı: % plakalı araç, % km yol, gecikme % gün, ceza % TL, alınan ödeme % TL%.',
                 p_kiralama_id, v_arac.plaka, p_iade_km - v_kiralama.baslangic_km,
                 GREATEST(current_date - v_kiralama.bitis, 0), v_ceza, GREATEST(v_bakiye, 0),
                 CASE WHEN v_bakiye > 0 THEN ' (' || p_odeme_yontemi || ')' ELSE '' END;

    IF v_yeni_durum = 'bakimda' THEN
        RAISE NOTICE 'Bakım gerekli: % plakalı araç son bakımdan bu yana % km yol yaptı; durumu "bakımda" yapıldı.',
                     v_arac.plaka, p_iade_km - v_son_bakim;
    END IF;
    IF v_bakiye < 0 THEN
        RAISE NOTICE 'Müşteriye iade edilecek fazla ödeme: % TL.', -v_bakiye;
    END IF;
END;
$$;

COMMENT ON PROCEDURE sp_arac_iade(INTEGER, INTEGER, TEXT, TEXT) IS
'İster 6 · Kural 6, 7, 8, 9: aktif kiralamayı bugün itibarıyla kapatır. Km kontrolü, gecikme cezası, kalan bakiye kadar ödeme kaydı; araç km güncellenir, 10.000 km bakım eşiği dolduysa araç bakımda. SECURITY DEFINER.';


-- -------------------------------------------------------------
-- sp_kiralama_iptal
-- Ne yapar : Henüz başlamamış (başlangıcı yarın ya da sonrası) aktif bir
--            kiralamayı iptal eder. Başlamış kiralama iptal edilemez;
--            iade süreciyle kapatılır.
-- Parametreler:
--   p_kiralama_id — iptal edilecek kiralama
--   p_neden       — iptal nedeni (zorunlu, kiralama.iptal_nedeni'ne yazılır)
-- Akış:
--   1) Kiralama var mı? FOR UPDATE ile kilitlenir; 'aktif' ve başlamamış mı?
--   2) Kural 7: oturumdaki personel kiralamanın şubesinde mi?
--   3) Durum 'iptal' yapılır, neden kaydedilir. İptal edilen kiralama
--      EXCLUDE kısıtının dışında kalır; tarihler başka kiralamaya açılır.
--   4) Araç durumu düzeltilir: araç 'kirada' görünüyor ama bugünü kapsayan
--      başka aktif kiralaması yoksa 'musait' yapılır.
--   5) Kiralamaya önceden ödeme alınmışsa iade edilecek tutar NOTICE ile
--      bildirilir (ödeme kayıtları muhasebe için silinmez).
--
-- İster : 6 · Kural 1, 7
-- -------------------------------------------------------------
CREATE PROCEDURE sp_kiralama_iptal(p_kiralama_id INTEGER, p_neden TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_kiralama kiralama%ROWTYPE;
    v_arac     arac%ROWTYPE;
    v_oturum   personel%ROWTYPE;
    v_odenen   NUMERIC(12,2);
BEGIN
    IF p_kiralama_id IS NULL OR nullif(btrim(p_neden), '') IS NULL THEN
        RAISE EXCEPTION 'Kiralama ve iptal nedeni boş bırakılamaz.'
            USING ERRCODE = 'null_value_not_allowed';
    END IF;

    -- 1) Kiralama ve durumu
    SELECT * INTO v_kiralama FROM kiralama WHERE kiralama_id = p_kiralama_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Kiralama bulunamadı (kiralama no: %).', p_kiralama_id
            USING ERRCODE = 'no_data_found';
    END IF;

    IF v_kiralama.durum <> 'aktif' THEN
        RAISE EXCEPTION 'Kiralama #% iptal edilemez; durumu: %.',
                        p_kiralama_id,
                        CASE v_kiralama.durum WHEN 'tamamlandi' THEN 'tamamlandı' ELSE 'zaten iptal' END
            USING ERRCODE = 'object_not_in_prerequisite_state',
                  HINT    = 'Yalnızca başlamamış aktif kiralamalar iptal edilebilir.';
    END IF;

    IF v_kiralama.baslangic <= current_date THEN
        RAISE EXCEPTION 'Kiralama #% başlamış (başlangıç: %); iptal edilemez.',
                        p_kiralama_id, to_char(v_kiralama.baslangic, 'DD.MM.YYYY')
            USING ERRCODE = 'object_not_in_prerequisite_state',
                  HINT    = 'Başlamış kiralama sp_arac_iade ile kapatılmalıdır.';
    END IF;

    -- 2) Kural 7
    SELECT * INTO v_arac FROM arac WHERE arac_id = v_kiralama.arac_id FOR UPDATE;

    v_oturum := fn_oturum_personeli();
    IF v_oturum.personel_id IS NOT NULL THEN
        IF v_oturum.rol = 'muhasebe' THEN
            RAISE EXCEPTION 'Muhasebe personeli kiralama iptal edemez.'
                USING ERRCODE = 'insufficient_privilege';
        END IF;
        IF v_oturum.rol <> 'yonetici' AND v_oturum.sube_id <> v_arac.sube_id THEN
            RAISE EXCEPTION 'Kiralama #% başka bir şubeye ait; yalnızca kendi şubenizin kiralamalarında işlem yapabilirsiniz.',
                            p_kiralama_id
                USING ERRCODE = 'insufficient_privilege',
                      HINT    = 'Kural 7.';
        END IF;
    END IF;

    -- 3) İptal
    UPDATE kiralama
    SET durum        = 'iptal',
        iptal_nedeni = left(btrim(p_neden), 255)
    WHERE kiralama_id = p_kiralama_id;

    -- 4) Araç durumu: bugün devam eden başka kiralama yoksa 'kirada' kalmamalı
    IF v_arac.durum = 'kirada' AND NOT EXISTS (
        SELECT 1 FROM kiralama k
        WHERE k.arac_id = v_arac.arac_id
          AND k.durum = 'aktif'
          AND k.baslangic <= current_date
    ) THEN
        UPDATE arac SET durum = 'musait' WHERE arac_id = v_arac.arac_id;
        RAISE NOTICE '% plakalı aracın durumu "müsait" olarak düzeltildi.', v_arac.plaka;
    END IF;

    -- 5) Önceden alınmış ödeme
    SELECT COALESCE(sum(tutar), 0) INTO v_odenen FROM odeme WHERE kiralama_id = p_kiralama_id;

    RAISE NOTICE 'Kiralama #% iptal edildi (% plakalı araç, % – %). Neden: %',
                 p_kiralama_id, v_arac.plaka,
                 to_char(v_kiralama.baslangic, 'DD.MM.YYYY'), to_char(v_kiralama.bitis, 'DD.MM.YYYY'),
                 btrim(p_neden);
    IF v_odenen > 0 THEN
        RAISE NOTICE 'Bu kiralama için % TL ödeme alınmış; müşteriye iadesi yapılmalıdır.', v_odenen;
    END IF;
END;
$$;

COMMENT ON PROCEDURE sp_kiralama_iptal(INTEGER, TEXT) IS
'İster 6 · Kural 1, 7: başlamamış aktif kiralamayı iptal eder, nedeni kaydeder; gerekiyorsa araç durumunu müsait yapar, alınmış ödeme varsa bildirir. SECURITY DEFINER.';



-- -------------------------------------------------------------
-- sp_musteri_ekle — yeni müşteri kaydı
-- İster 6 (procedure), İster 9 (musteri tablosuna yetki vermeden yazma)
-- Şube personelinin musteri tablosunda hiçbir yetkisi yoktur; müşteriyi
-- yalnızca bu procedure ile ekler, yalnızca maskeli view'dan görür.
-- Tekrarı UNIQUE kısıtları (uq_musteri_*) engeller; procedure onların
-- hatasını Türkçe mesaja çevirir.
-- Kural 2 (21 yaş, 2 yıllık ehliyet) kaydı engellemez, çünkü kiralamanın
-- başladığı güne göre denetlenir (sp_kiralama_olustur). Burada bilgi verilir.
-- -------------------------------------------------------------
CREATE PROCEDURE sp_musteri_ekle(
    p_tc_no          TEXT,
    p_ad             TEXT,
    p_soyad          TEXT,
    p_dogum_tarihi   DATE,
    p_telefon        TEXT,
    p_ehliyet_no     TEXT,
    p_ehliyet_tarihi DATE,
    p_email          TEXT DEFAULT NULL,
    INOUT p_musteri_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_oturum     personel%ROWTYPE;
    v_tc         TEXT := btrim(p_tc_no);
    v_ad         TEXT := btrim(p_ad);
    v_soyad      TEXT := btrim(p_soyad);
    v_ehliyet_no TEXT := btrim(p_ehliyet_no);
    v_email      TEXT := nullif(lower(btrim(p_email)), '');       -- boş e-posta NULL olur
    v_telefon    TEXT := regexp_replace(p_telefon, '[^0-9]', '', 'g');
    v_kisit      TEXT;
BEGIN
    -- 1) Yetki: muhasebe müşteri ekleyemez (EXECUTE yetkisi de yoktur, 08)
    v_oturum := fn_oturum_personeli();
    IF v_oturum.rol = 'muhasebe' THEN
        RAISE EXCEPTION 'Muhasebe personeli müşteri ekleyemez.'
            USING ERRCODE = 'insufficient_privilege';
    END IF;

    -- 2) Zorunlu alanlar
    IF nullif(v_tc, '') IS NULL OR nullif(v_ad, '') IS NULL OR nullif(v_soyad, '') IS NULL
       OR nullif(v_telefon, '') IS NULL OR nullif(v_ehliyet_no, '') IS NULL
       OR p_dogum_tarihi IS NULL OR p_ehliyet_tarihi IS NULL THEN
        RAISE EXCEPTION 'TC no, ad, soyad, doğum tarihi, telefon, ehliyet no ve ehliyet tarihi boş bırakılamaz.'
            USING ERRCODE = 'null_value_not_allowed';
    END IF;

    IF length(v_ad) > 50 OR length(v_soyad) > 50 OR length(v_ehliyet_no) > 20 OR length(v_email) > 150 THEN
        RAISE EXCEPTION 'Ad ve soyad en fazla 50, ehliyet no 20, e-posta 150 karakter olabilir.'
            USING ERRCODE = 'invalid_parameter_value';
    END IF;

    -- 3) Biçim kontrolleri (tabloda da CHECK ile korunur: chk_musteri_*)
    IF v_tc !~ '^[1-9][0-9]{10}$' THEN
        RAISE EXCEPTION 'TC kimlik numarası 11 haneli olmalı ve 0 ile başlamamalıdır.'
            USING ERRCODE = 'check_violation';
    END IF;

    IF v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' THEN
        RAISE EXCEPTION 'E-posta adresi geçersiz.'
            USING ERRCODE = 'check_violation',
                  HINT    = 'Örnek: ad.soyad@ornek.com';
    END IF;

    -- Telefon tek biçimde saklanır: 0XXXXXXXXXX (+90 ve baştaki 0 eksikliği düzeltilir)
    v_telefon := CASE
                     WHEN v_telefon ~ '^90[0-9]{10}$'   THEN substr(v_telefon, 3)
                     WHEN v_telefon ~ '^0[0-9]{10}$'    THEN substr(v_telefon, 2)
                     ELSE v_telefon
                 END;
    IF v_telefon !~ '^[1-9][0-9]{9}$' THEN
        RAISE EXCEPTION 'Telefon numarası geçersiz.'
            USING ERRCODE = 'invalid_parameter_value',
                  HINT    = 'Örnek: 0532 123 45 67';
    END IF;
    v_telefon := '0' || v_telefon;

    -- 4) Tarihler
    IF p_dogum_tarihi > current_date OR p_ehliyet_tarihi > current_date THEN
        RAISE EXCEPTION 'Doğum tarihi ve ehliyet tarihi gelecekte olamaz.'
            USING ERRCODE = 'invalid_parameter_value';
    END IF;

    IF p_ehliyet_tarihi < p_dogum_tarihi + INTERVAL '18 years' THEN
        RAISE EXCEPTION 'Ehliyet, müşteri 18 yaşına girmeden alınmış görünüyor.'
            USING ERRCODE = 'check_violation',
                  HINT    = 'Doğum tarihini ve ehliyet tarihini kontrol edin.';
    END IF;

    -- 5) Kayıt (kayit_tarihi DEFAULT current_date)
    BEGIN
        INSERT INTO musteri (tc_no, ad, soyad, dogum_tarihi, telefon, email, ehliyet_no, ehliyet_tarihi)
        VALUES (v_tc, v_ad, v_soyad, p_dogum_tarihi, v_telefon, v_email, v_ehliyet_no, p_ehliyet_tarihi)
        RETURNING musteri_id INTO p_musteri_id;
    EXCEPTION WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS v_kisit = CONSTRAINT_NAME;
        RAISE EXCEPTION '%', CASE v_kisit
                WHEN 'uq_musteri_tc_no'      THEN 'Bu TC kimlik numarası başka bir müşteride kayıtlı.'
                WHEN 'uq_musteri_email'      THEN 'Bu e-posta başka bir müşteride kayıtlı.'
                WHEN 'uq_musteri_ehliyet_no' THEN 'Bu ehliyet numarası başka bir müşteride kayıtlı.'
                ELSE 'Bu müşteri zaten kayıtlı.'
            END
            USING ERRCODE = 'unique_violation', CONSTRAINT = v_kisit;
    END;

    RAISE NOTICE 'Müşteri #% kaydedildi: % %.', p_musteri_id, v_ad, v_soyad;

    -- 6) Kural 2 bilgisi
    IF p_dogum_tarihi + INTERVAL '21 years' > current_date
       OR p_ehliyet_tarihi + INTERVAL '2 years' > current_date THEN
        RAISE NOTICE 'Kural 2: müşteri % tarihinden itibaren araç kiralayabilir.',
                     to_char(GREATEST(p_dogum_tarihi + INTERVAL '21 years',
                                      p_ehliyet_tarihi + INTERVAL '2 years'), 'DD.MM.YYYY');
    END IF;
END;
$$;

COMMENT ON PROCEDURE sp_musteri_ekle(TEXT, TEXT, TEXT, DATE, TEXT, TEXT, DATE, TEXT, INTEGER) IS
'İster 6, 9: yeni müşteri kaydı. Zorunlu alan, biçim ve tarih kontrolü; TC, e-posta ve ehliyet no tekrarı UNIQUE ile reddedilir. Oluşan musteri_id INOUT parametresiyle döner. SECURITY DEFINER.';


-- =============================================================
-- EXECUTE yetkisi
-- Procedure'ler oluşturulunca EXECUTE yetkisi varsayılan olarak PUBLIC'e
-- verilir. SECURITY DEFINER oldukları için bu yetki geri alınır; 08'de
-- yalnızca rol_sube_personeli, rol_yonetici ve app_kullanici'ya verilecek.
-- =============================================================
REVOKE EXECUTE ON PROCEDURE sp_kiralama_olustur(INTEGER, INTEGER, INTEGER, DATE, DATE, INTEGER) FROM PUBLIC;
REVOKE EXECUTE ON PROCEDURE sp_arac_iade(INTEGER, INTEGER, TEXT, TEXT) FROM PUBLIC;
REVOKE EXECUTE ON PROCEDURE sp_kiralama_iptal(INTEGER, TEXT) FROM PUBLIC;
REVOKE EXECUTE ON PROCEDURE sp_musteri_ekle(TEXT, TEXT, TEXT, DATE, TEXT, TEXT, DATE, TEXT, INTEGER) FROM PUBLIC;
