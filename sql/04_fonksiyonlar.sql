-- =============================================================
-- Araç Kiralama Sistemi — Fonksiyonlar
-- Kullanıcı tanımlı fonksiyonlar (CREATE FUNCTION).
-- Veritabanı: PostgreSQL
-- =============================================================
--
-- İster 8 : En az 2 kullanıcı tanımlı fonksiyon. Bu dosyada 8 fonksiyon:
--             fn_indirim_orani, fn_kiralama_ucreti, fn_arac_musait_mi,
--             fn_gecikme_cezasi, fn_oturum_personeli,
--             fn_maskele_tc, fn_maskele_telefon, fn_maskele_email
-- İster 9 : Maskeleme fonksiyonları (fn_maskele_*). Maskeli view'lar (05) ve
--           rol yetkileri (08) bu fonksiyonları kullanır.
--
-- Volatility (oynaklık) kategorileri:
--   IMMUTABLE : Sonuç yalnızca parametrelere bağlıdır; tabloya veya zamana
--               bakmaz. Planlayıcı sonucu önceden hesaplayabilir, fonksiyon
--               indeks ifadelerinde kullanılabilir.
--   STABLE    : Tablo okur ya da current_date kullanır. Tek bir sorgu
--               içinde aynı parametrelerle aynı sonucu verir, ama veri
--               değişince sonuç değişebilir. IMMUTABLE işaretlenirse
--               planlayıcı eski sonucu önbelleğe alıp yanlış cevap verebilir.
--   (VOLATILE : Veri değiştiren ya da her çağrıda farklı sonuç verebilen
--               fonksiyonlar için; burada gerek yok.)
--
-- Hata kodları (SQLSTATE):
--   P0002 (no_data_found)           : Araç / kiralama bulunamadı
--   22004 (null_value_not_allowed)  : Zorunlu parametre NULL
--   22023 (invalid_parameter_value) : Geçersiz tarih aralığı / süre
--   55000 (object_not_in_prerequisite_state) : Kiralama uygun durumda değil
-- =============================================================


-- -------------------------------------------------------------
-- fn_indirim_orani(p_gun INTEGER) → NUMERIC
-- Ne yapar   : Kiralama süresine göre indirim oranını döndürür.
--              30+ gün → 0.20, 7–29 gün → 0.10, daha kısa → 0.
-- Parametre  : p_gun — kiralama süresi (gün)
-- Dönüş      : İndirim oranı (0, 0.10 ya da 0.20)
-- Volatility : IMMUTABLE — yalnızca parametreye bağlı saf hesaplama.
-- İster      : İster 8; Kural 5. İndirim kuralının tek tanımlandığı yer;
--              fn_kiralama_ucreti ve ileride view'lar bunu kullanır.
-- -------------------------------------------------------------
CREATE FUNCTION fn_indirim_orani(p_gun INTEGER)
RETURNS NUMERIC
LANGUAGE sql
IMMUTABLE
STRICT
PARALLEL SAFE
AS $$
    SELECT CASE WHEN p_gun >= 30 THEN 0.20
                WHEN p_gun >= 7  THEN 0.10
                ELSE 0 END::numeric;
$$;

COMMENT ON FUNCTION fn_indirim_orani(INTEGER) IS
'Kural 5: süreye göre indirim oranı. 30+ gün %20, 7-29 gün %10, diğer 0. IMMUTABLE.';


-- -------------------------------------------------------------
-- fn_kiralama_ucreti(p_arac_id, p_baslangic, p_bitis) → NUMERIC(10,2)
-- Ne yapar   : Yeni bir kiralama için ücret hesaplar:
--              gün × aracın güncel günlük ücreti × (1 − indirim oranı).
--              Gün = p_bitis − p_baslangic (Kural 4'teki süre tanımı).
-- Parametre  : p_arac_id   — araç
--              p_baslangic — kiralama başlangıcı
--              p_bitis     — planlanan iade günü
-- Dönüş      : İndirimli toplam ücret (2 ondalık)
-- Hatalar    : Parametre NULL, bitiş başlangıçtan önce/aynı gün, süre 90
--              günü aşıyor ya da araç yok → RAISE EXCEPTION.
-- Volatility : STABLE — arac tablosundan güncel fiyatı okur. Fiyat
--              değişince sonuç da değişir; bu yüzden IMMUTABLE olamaz.
--              Bir sorgu içinde ise sonuç sabittir.
-- Not        : Aracın GÜNCEL fiyatını kullanır; yani teklif ve yeni
--              kiralama içindir. Geçmiş kiralamaların tutarı, kiralama
--              tablosundaki tarihsel gunluk_ucret ile hesaplanmıştır (Kural 10).
-- İster      : İster 8; Kural 4, 5.
-- -------------------------------------------------------------
CREATE FUNCTION fn_kiralama_ucreti(p_arac_id INTEGER, p_baslangic DATE, p_bitis DATE)
RETURNS NUMERIC(10,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_gunluk_ucret arac.gunluk_ucret%TYPE;
    v_gun          INTEGER;
BEGIN
    IF p_arac_id IS NULL OR p_baslangic IS NULL OR p_bitis IS NULL THEN
        RAISE EXCEPTION 'Araç, başlangıç ve bitiş tarihi boş olamaz.'
            USING ERRCODE = 'null_value_not_allowed';
    END IF;

    v_gun := p_bitis - p_baslangic;

    IF v_gun < 1 THEN
        RAISE EXCEPTION 'Geçersiz tarih aralığı: bitiş (%) başlangıçtan (%) sonra olmalı.',
                        p_bitis, p_baslangic
            USING ERRCODE = 'invalid_parameter_value',
                  HINT    = 'Kiralama en az 1 gün sürmelidir.';
    END IF;

    IF v_gun > 90 THEN
        RAISE EXCEPTION 'Kiralama süresi % gün; en fazla 90 gün olabilir.', v_gun
            USING ERRCODE = 'invalid_parameter_value';
    END IF;

    SELECT a.gunluk_ucret INTO v_gunluk_ucret
    FROM arac a
    WHERE a.arac_id = p_arac_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Araç bulunamadı: arac_id = %', p_arac_id
            USING ERRCODE = 'no_data_found';
    END IF;

    RETURN round(v_gun * v_gunluk_ucret * (1 - fn_indirim_orani(v_gun)), 2);
END;
$$;

COMMENT ON FUNCTION fn_kiralama_ucreti(INTEGER, DATE, DATE) IS
'Kural 4-5: gün × aracın güncel günlük ücreti × (1 - indirim). Geçersiz tarih veya olmayan araçta hata verir. STABLE.';


-- -------------------------------------------------------------
-- fn_arac_musait_mi(p_arac_id, p_baslangic, p_bitis) → BOOLEAN
-- Ne yapar   : Aracın verilen aralıkta kiralanabilir olup olmadığını söyler.
--              FALSE döner:
--                a) Araç 'bakimda' veya 'pasif' ise (Kural 3)
--                b) İptal edilmemiş bir kiralamanın [baslangic, bitis)
--                   aralığı istenen aralıkla çakışıyorsa (Kural 1, && operatörü)
--                c) Aracın, planlanan bitişi geçmiş ama henüz iade
--                   edilmemiş (gecikmiş) aktif bir kiralaması varsa ve
--                   istenen aralık o kiralamanın başlangıcından sonra
--                   bitiyorsa. Araç teslim edilene kadar meşgul sayılır.
--                   Bu, EXCLUDE kısıtının yalnızca planlanan tarihlere bakmasından
--                   doğan boşluğu kapatır.
-- Parametre  : p_arac_id, p_baslangic, p_bitis (aralık yarı açık: [baslangic, bitis))
-- Dönüş      : TRUE = müsait, FALSE = müsait değil
-- Hatalar    : Parametre NULL, geçersiz aralık ya da araç yok → RAISE EXCEPTION.
-- Volatility : STABLE — arac ve kiralama tablolarını okur ve current_date
--              kullanır (gecikme kontrolü).
-- Not        : (b)'deki ifade EXCLUDE kısıtının ifadesiyle aynıdır
--              (arac_id =, daterange(baslangic, bitis, '[)') &&); böylece
--              planlayıcı kısıtın GiST indeksini kullanabilir.
-- İster      : İster 8; Kural 1, 3.
-- -------------------------------------------------------------
CREATE FUNCTION fn_arac_musait_mi(p_arac_id INTEGER, p_baslangic DATE, p_bitis DATE)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_durum arac.durum%TYPE;
BEGIN
    IF p_arac_id IS NULL OR p_baslangic IS NULL OR p_bitis IS NULL THEN
        RAISE EXCEPTION 'Araç, başlangıç ve bitiş tarihi boş olamaz.'
            USING ERRCODE = 'null_value_not_allowed';
    END IF;

    IF p_bitis <= p_baslangic THEN
        RAISE EXCEPTION 'Geçersiz tarih aralığı: bitiş (%) başlangıçtan (%) sonra olmalı.',
                        p_bitis, p_baslangic
            USING ERRCODE = 'invalid_parameter_value';
    END IF;

    SELECT a.durum INTO v_durum
    FROM arac a
    WHERE a.arac_id = p_arac_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Araç bulunamadı: arac_id = %', p_arac_id
            USING ERRCODE = 'no_data_found';
    END IF;

    -- a) Bakımdaki ya da filodan çıkarılmış araç kiralanamaz
    IF v_durum IN ('bakimda', 'pasif') THEN
        RETURN FALSE;
    END IF;

    -- b) Tarih çakışması (iptaller hariç)
    IF EXISTS (
        SELECT 1
        FROM kiralama k
        WHERE k.arac_id = p_arac_id
          AND k.durum <> 'iptal'
          AND daterange(k.baslangic, k.bitis, '[)') && daterange(p_baslangic, p_bitis, '[)')
    ) THEN
        RETURN FALSE;
    END IF;

    -- c) Gecikmiş ve henüz iade edilmemiş aktif kiralama
    IF EXISTS (
        SELECT 1
        FROM kiralama k
        WHERE k.arac_id = p_arac_id
          AND k.durum = 'aktif'
          AND k.bitis <= current_date
          AND p_bitis > k.baslangic
    ) THEN
        RETURN FALSE;
    END IF;

    RETURN TRUE;
END;
$$;

COMMENT ON FUNCTION fn_arac_musait_mi(INTEGER, DATE, DATE) IS
'Kural 1, 3: araç bakımda/pasifse, iptal olmayan bir kiralamayla tarih çakışıyorsa (&&) ya da gecikmiş aktif kiralaması varsa FALSE. STABLE.';


-- -------------------------------------------------------------
-- fn_gecikme_cezasi(p_kiralama_id, p_iade_tarihi) → NUMERIC(10,2)
-- Ne yapar   : Verilen iade tarihine göre geç iade cezasını hesaplar:
--              max(iade − bitis, 0) × kiralamanın günlük ücreti × 1,5.
--              Kiralamaya kopyalanmış (tarihsel) günlük ücret kullanılır,
--              aracın güncel fiyatı değil (Kural 10). Erken ya da zamanında
--              iadede ceza 0'dır.
-- Parametre  : p_kiralama_id — kiralama
--              p_iade_tarihi — (gerçekleşen ya da varsayılan) iade günü
-- Dönüş      : Ceza tutarı (2 ondalık), gecikme yoksa 0
-- Hatalar    : Parametre NULL, kiralama yok, kiralama iptal edilmiş ya da
--              iade tarihi başlangıçtan önce → RAISE EXCEPTION.
-- Volatility : STABLE — kiralama tablosunu okur.
-- İster      : İster 8; Kural 6, 10.
-- -------------------------------------------------------------
CREATE FUNCTION fn_gecikme_cezasi(p_kiralama_id INTEGER, p_iade_tarihi DATE)
RETURNS NUMERIC(10,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_kiralama kiralama%ROWTYPE;
BEGIN
    IF p_kiralama_id IS NULL OR p_iade_tarihi IS NULL THEN
        RAISE EXCEPTION 'Kiralama ve iade tarihi boş olamaz.'
            USING ERRCODE = 'null_value_not_allowed';
    END IF;

    SELECT * INTO v_kiralama
    FROM kiralama k
    WHERE k.kiralama_id = p_kiralama_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Kiralama bulunamadı: kiralama_id = %', p_kiralama_id
            USING ERRCODE = 'no_data_found';
    END IF;

    IF v_kiralama.durum = 'iptal' THEN
        RAISE EXCEPTION 'Kiralama % iptal edilmiş; ceza hesaplanamaz.', p_kiralama_id
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    IF p_iade_tarihi < v_kiralama.baslangic THEN
        RAISE EXCEPTION 'İade tarihi (%) kiralama başlangıcından (%) önce olamaz.',
                        p_iade_tarihi, v_kiralama.baslangic
            USING ERRCODE = 'invalid_parameter_value';
    END IF;

    RETURN round(GREATEST(p_iade_tarihi - v_kiralama.bitis, 0)
                 * v_kiralama.gunluk_ucret * 1.5, 2);
END;
$$;

COMMENT ON FUNCTION fn_gecikme_cezasi(INTEGER, DATE) IS
'Kural 6: max(iade - bitis, 0) × kiralamadaki (tarihsel) günlük ücret × 1,5. İptal ya da olmayan kiralamada hata verir. STABLE.';


-- -------------------------------------------------------------
-- fn_oturum_personeli() → personel
-- Ne yapar   : İşlemi yapan kullanıcının personel kaydını döndürür.
--              İşlemi yapan kullanıcı:
--                - oturumda SET ROLE yapılmışsa o rol (current_setting('role')),
--                - yapılmamışsa oturumu açan kullanıcı (session_user).
--              Bu kullanıcı bir personel değilse (postgres, app_kullanici)
--              bütün alanları NULL olan bir satır döner.
-- Neden current_user değil: 06'daki procedure'ler SECURITY DEFINER'dır.
--              Böyle bir procedure'ün içinde current_user, çağıran kişi
--              değil procedure'ün sahibidir.
-- Neden SET ROLE değeri: Ön yüz veritabanına hep app_kullanici ile bağlanır
--              ve giriş yapan demo kullanıcıya her işlemde SET LOCAL ROLE
--              ile geçer. O durumda session_user app_kullanici'dir; işlemi
--              yapan kişi SET ROLE ile seçilen roldür. 'role' ayarı
--              SECURITY DEFINER içinde değişmez ve taklit edilemez:
--              PostgreSQL SET ROLE'e (set_config ile de) yalnızca oturum
--              kullanıcısının geçebileceği roller için izin verir.
--              psql'den doğrudan bağlanılınca (SET ROLE yok) session_user
--              kullanılır.
-- Dönüş      : personel satırı (bulunamazsa alanları NULL)
-- Volatility : STABLE — personel tablosunu okur.
-- İster      : İster 8, 9; Kural 7 (procedure'lerin şube kontrolü).
-- -------------------------------------------------------------
CREATE FUNCTION fn_oturum_personeli()
RETURNS personel
LANGUAGE sql
STABLE
AS $$
    SELECT p.*
    FROM personel p
    WHERE p.db_kullanici = COALESCE(NULLIF(current_setting('role'), 'none'),
                                    session_user::text);
$$;

COMMENT ON FUNCTION fn_oturum_personeli() IS
'Kural 7: işlemi yapan kullanıcının (SET ROLE ile seçilen rol, yoksa session_user) personel kaydı; personel değilse alanları NULL. SECURITY DEFINER procedure içinde de doğru kişiyi verir. STABLE.';


-- =============================================================
-- Maskeleme fonksiyonları — İster 9
-- Ortak özellikler:
--   IMMUTABLE     : Yalnızca girdiye bağlı metin işlemi.
--   STRICT        : NULL girişte fonksiyon hiç çalışmadan NULL döner.
--   PARALLEL SAFE : Paralel sorgularda güvenle kullanılabilir.
-- Şube personeli müşteri verisini yalnızca bu fonksiyonlarla maskelenmiş
-- view'lardan görecektir (05, 08).
-- =============================================================

-- -------------------------------------------------------------
-- fn_maskele_tc(p_tc TEXT) → TEXT
-- Ne yapar   : İlk 3 ve son 2 karakter dışındakileri '*' yapar.
--              '12345678901' → '123******01'
--              5 karakter veya daha kısa girişin tamamı maskelenir.
-- Parametre  : p_tc — TC kimlik numarası
-- Dönüş      : Maskelenmiş metin; NULL → NULL
-- İster      : İster 8, 9.
-- -------------------------------------------------------------
CREATE FUNCTION fn_maskele_tc(p_tc TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
STRICT
PARALLEL SAFE
AS $$
    SELECT CASE
               WHEN length(p_tc) <= 5 THEN repeat('*', length(p_tc))
               ELSE left(p_tc, 3) || repeat('*', length(p_tc) - 5) || right(p_tc, 2)
           END;
$$;

COMMENT ON FUNCTION fn_maskele_tc(TEXT) IS
'İster 9: TC no maskeleme. İlk 3 ve son 2 hane görünür: 12345678901 → 123******01. NULL → NULL. IMMUTABLE.';


-- -------------------------------------------------------------
-- fn_maskele_telefon(p_tel TEXT) → TEXT
-- Ne yapar   : Telefonun yalnızca ilk 4 ve son 4 hanesini gösterir.
--              Boşluk, tire, parantez gibi işaretler atılır. Numara yerel
--              biçime (0XXX...) getirilir: başında 0 olmayan 10 haneli GSM
--              numarasına 0 eklenir, +90 ülke kodu 0'a çevrilir.
--              '05321234567'       → '0532 *** 45 67'
--              '0532 123 45 67'    → '0532 *** 45 67'
--              '+90 532 123 45 67' → '0532 *** 45 67'
--              11 haneden farklı uzunluktaki numaralarda ilk 4 ve son 2
--              hane görünür, aradaki haneler '*' olur. 6 haneden kısa
--              numaranın tamamı maskelenir.
-- Parametre  : p_tel — telefon numarası (herhangi bir biçimde)
-- Dönüş      : Maskelenmiş metin; NULL → NULL
-- İster      : İster 8, 9.
-- -------------------------------------------------------------
CREATE FUNCTION fn_maskele_telefon(p_tel TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
STRICT
PARALLEL SAFE
AS $$
DECLARE
    v_rakam TEXT := regexp_replace(p_tel, '[^0-9]', '', 'g');
BEGIN
    IF length(v_rakam) = 12 AND left(v_rakam, 2) = '90' THEN
        v_rakam := '0' || substr(v_rakam, 3);      -- +90 5XX ... → 05XX ...
    ELSIF length(v_rakam) = 10 AND left(v_rakam, 1) = '5' THEN
        v_rakam := '0' || v_rakam;                 -- 5XX ... → 05XX ...
    END IF;

    IF length(v_rakam) = 11 THEN
        RETURN left(v_rakam, 4) || ' *** ' || substr(v_rakam, 8, 2) || ' ' || right(v_rakam, 2);
    ELSIF length(v_rakam) >= 6 THEN
        RETURN left(v_rakam, 4) || repeat('*', length(v_rakam) - 6) || right(v_rakam, 2);
    ELSE
        RETURN repeat('*', length(v_rakam));
    END IF;
END;
$$;

COMMENT ON FUNCTION fn_maskele_telefon(TEXT) IS
'İster 9: telefon maskeleme. İlk 4 ve son 4 hane görünür: 05321234567 → 0532 *** 45 67. NULL → NULL. IMMUTABLE.';


-- -------------------------------------------------------------
-- fn_maskele_email(p_email TEXT) → TEXT
-- Ne yapar   : '@' öncesindeki kısmın ilk ve son karakteri dışındakileri
--              '***' ile gizler; alan adı görünür kalır.
--              'ahmet.yilmaz@mail.com' → 'a***z@mail.com'
--              Yerel kısım tek karakterse: 'a@mail.com' → 'a***@mail.com'
--              '@' içermeyen girişte yalnızca ilk karakter görünür.
-- Parametre  : p_email — e-posta adresi
-- Dönüş      : Maskelenmiş metin; NULL → NULL
-- İster      : İster 8, 9.
-- -------------------------------------------------------------
CREATE FUNCTION fn_maskele_email(p_email TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
STRICT
PARALLEL SAFE
AS $$
DECLARE
    v_at    INTEGER := position('@' IN p_email);
    v_yerel TEXT;
BEGIN
    IF v_at = 0 THEN
        RETURN left(p_email, 1) || '***';
    END IF;

    v_yerel := left(p_email, v_at - 1);

    RETURN CASE WHEN length(v_yerel) <= 1 THEN v_yerel || '***'
                ELSE left(v_yerel, 1) || '***' || right(v_yerel, 1) END
           || substr(p_email, v_at);
END;
$$;

COMMENT ON FUNCTION fn_maskele_email(TEXT) IS
'İster 9: e-posta maskeleme. Yerel kısmın ilk ve son karakteri görünür: ahmet.yilmaz@mail.com → a***z@mail.com. NULL → NULL. IMMUTABLE.';
