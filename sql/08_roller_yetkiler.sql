-- =============================================================
-- Araç Kiralama Sistemi — Roller ve Yetkiler
-- Roller (CREATE ROLE), yetkiler (GRANT/REVOKE), Row-Level Security.
-- Veritabanı: PostgreSQL 17
-- =============================================================
--
-- İster 9 : Yetkilendirme ve maskeleme
--   * Roller ve en az yetki prensibi (GRANT/REVOKE, kolon bazlı yetki)
--   * RLS: personel yalnızca kendi şubesinin araç ve kiralamalarını görür (Kural 7)
--   * Maskeleme: müşteri verisi yalnızca v_musteri_maskeli (05) üzerinden
-- Ayrıntılı anlatım ve rol × nesne matrisi: docs/yetkilendirme.md
-- Testler: tests/yetki_testleri.sh
--
-- Tekrar çalıştırılabilirlik:
--   Roller veritabanına değil sunucuya (cluster) aittir; kur.sh public
--   şemasını silse de roller kalır. Bu yüzden roller "yoksa oluştur"
--   mantığıyla oluşturulur, şifre ve üyelikler her kurulumda yeniden
--   verilir. Şemadaki nesnelerin yetkileri ve politikaları şema ile birlikte
--   silindiği için her kurulumda baştan verilir.
--
-- Sahiplik notu:
--   Tüm nesnelerin sahibi kurulumu yapan süper kullanıcıdır (postgres).
--   Süper kullanıcı RLS'ten her zaman muaftır (FORCE ROW LEVEL SECURITY de
--   bunu değiştirmez). Sonuçları:
--     - Sahibinin yetkisiyle çalışan view'lar (varsayılan) RLS'i atlar
--       → şube bazlı view'lar security_invoker = true yapılır (bölüm 5).
--     - SECURITY DEFINER procedure'ler (06) RLS'i atlar → şube kontrolü
--       procedure'lerin içinde açıkça yapılır (06, fn_oturum_personeli).
--   Üretimde nesnelerin süper kullanıcı olmayan ayrı bir sahip rolüne
--   devredilmesi daha güvenli olur (docs/yetkilendirme.md).
-- =============================================================


-- =============================================================
-- 0) Demo şifresi
-- kur.sh / kur.ps1, .env'deki DEMO_SIFRE değerini -v demo_sifre=... ile
-- geçirir. Tanımlı değilse aşağıdaki sabit kullanılır.
-- !!! SADECE GELİŞTİRME İÇİN. Üretimde her kullanıcının ayrı ve güçlü
-- !!! bir şifresi olmalı; şifreler kaynak kodda tutulmamalıdır.
-- =============================================================
\if :{?demo_sifre}
\else
\set demo_sifre 'gelistirme'
\endif


-- =============================================================
-- 1) Roller — İster 9
-- Grup rolleri (NOLOGIN): yetkiler bunlara verilir, kullanıcılar üye olur.
-- Giriş yapabilen roller (LOGIN): app_kullanici ve demo kullanıcılar.
-- =============================================================
DO $$
DECLARE
    v_rol TEXT;
BEGIN
    FOREACH v_rol IN ARRAY ARRAY['rol_yonetici', 'rol_sube_personeli', 'rol_muhasebe'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_rol) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', v_rol);
            RAISE NOTICE 'Rol oluşturuldu: %', v_rol;
        END IF;
    END LOOP;

    FOREACH v_rol IN ARRAY ARRAY['app_kullanici', 'yonetici1', 'personel_ist', 'personel_ank', 'muhasebe1'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_rol) THEN
            EXECUTE format('CREATE ROLE %I LOGIN', v_rol);
            RAISE NOTICE 'Kullanıcı oluşturuldu: %', v_rol;
        END IF;
    END LOOP;
END
$$;

-- Grup rolleri giriş yapamaz; LOGIN rollerinin özellikleri her kurulumda
-- aynı hale getirilir (biri elle değiştirilmiş olsa bile).
ALTER ROLE rol_yonetici       NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;
ALTER ROLE rol_sube_personeli NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;
ALTER ROLE rol_muhasebe       NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;

-- Şifreler psql değişkeninden gelir (DO bloğunun içinde psql değişkeni
-- kullanılamadığı için ayrı ALTER ROLE komutlarıyla verilir).
ALTER ROLE app_kullanici LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'demo_sifre';
ALTER ROLE yonetici1     LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'demo_sifre';
ALTER ROLE personel_ist  LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'demo_sifre';
ALTER ROLE personel_ank  LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'demo_sifre';
ALTER ROLE muhasebe1     LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'demo_sifre';

-- Buradan dosya sonuna kadar bildirimler gizlenir: tekrar kurulumda üyelik
-- ("already been granted") ve DROP POLICY IF EXISTS ("does not exist")
-- bildirimleri yalnızca gürültüdür. Hatalar yine gösterilir.
SET client_min_messages = warning;

-- Üyelikler (tekrar verilmesi hata değildir)
GRANT rol_yonetici       TO yonetici1;
GRANT rol_sube_personeli TO personel_ist, personel_ank;
GRANT rol_muhasebe       TO muhasebe1;
-- app_kullanici hiçbir grup rolünün yetkisini miras almaz; kendi yetkileri
-- aşağıda doğrudan verilir.

-- Ön yüz için: app_kullanici, giriş yapan demo kullanıcıya her işlemde
-- SET LOCAL ROLE ile geçer. Böylece yetki, maskeleme ve RLS ön yüzde değil
-- veritabanında, o kullanıcının yetkileriyle uygulanır.
--   SET TRUE     : SET ROLE ile bu kullanıcılara geçebilir.
--   INHERIT FALSE: Bu kullanıcıların yetkilerini MİRAS ALMAZ. Düz
--                  "GRANT yonetici1 TO app_kullanici" yazılsaydı (INHERIT
--                  varsayılan olarak açık) app_kullanici, SET ROLE yapmadan
--                  da rol_yonetici'nin bütün yetkilerine sahip olurdu ve
--                  "tablolara yazamaz" kuralı delinirdi. RLS politikalarındaki
--                  TO rol_... eşleşmesi de miras alınan yetkiye bakar; bu
--                  yüzden app_kullanici kendi adına yönetici politikalarından
--                  yararlanamaz.
--   ADMIN FALSE  : Bu üyeliği başkasına veremez (varsayılan).
-- (WITH INHERIT/SET seçenekleri PostgreSQL 16+; tekrar verilince seçenekler
-- güncellenir.)
GRANT yonetici1, personel_ist, personel_ank, muhasebe1 TO app_kullanici
    WITH INHERIT FALSE, SET TRUE;

-- ---- Diğer personelin hesapları ----
-- personel tablosunda db_kullanici'si olan herkes için hesap açılır ve
-- personel.rol'e karşılık gelen grup rolü verilir. Kurallar yukarıdaki dört
-- kullanıcıyla aynıdır. Yeni bir personel eklenince bu dosyayı tekrar
-- çalıştırmak yeterlidir; yeni yetki ya da RLS politikası yazılmaz.
DO $$
DECLARE
    v_p RECORD;
BEGIN
    FOR v_p IN
        SELECT p.db_kullanici,
               CASE p.rol WHEN 'yonetici' THEN 'rol_yonetici'
                          WHEN 'muhasebe' THEN 'rol_muhasebe'
                          ELSE 'rol_sube_personeli' END AS grup_rolu
        FROM personel p
        WHERE p.db_kullanici IS NOT NULL
        ORDER BY p.personel_id
    LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_p.db_kullanici) THEN
            EXECUTE format('CREATE ROLE %I LOGIN', v_p.db_kullanici);
        END IF;
        EXECUTE format('GRANT %I TO %I', v_p.grup_rolu, v_p.db_kullanici);
        EXECUTE format('GRANT %I TO app_kullanici WITH INHERIT FALSE, SET TRUE', v_p.db_kullanici);
    END LOOP;
END
$$;

-- Şifre ve özellikler: psql değişkeni DO içinde kullanılamadığı için
-- komutlar SELECT ile üretilir, \gexec her satırı komut olarak çalıştırır.
SELECT format('ALTER ROLE %I LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD %L',
              p.db_kullanici, :'demo_sifre')
FROM personel p
WHERE p.db_kullanici IS NOT NULL
\gexec


-- =============================================================
-- 2) PUBLIC'ten gereksiz yetkileri geri al — en az yetki prensibi
-- PUBLIC, sunucudaki BÜTÜN rolleri temsil eder. Varsayılan olarak:
--   - her rol her veritabanına bağlanabilir ve geçici tablo açabilir,
--   - public şemasını kullanabilir (kur.sh USAGE verir),
--   - yeni fonksiyonları ve procedure'leri çalıştırabilir.
-- Bunlar geri alınır ve yalnızca bu projenin rollerine verilir.
-- =============================================================
DO $$
BEGIN
    EXECUTE format('REVOKE ALL ON DATABASE %I FROM PUBLIC', current_database());
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO rol_yonetici, rol_sube_personeli, rol_muhasebe, app_kullanici',
                   current_database());
END
$$;

REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO rol_yonetici, rol_sube_personeli, rol_muhasebe, app_kullanici;


-- =============================================================
-- 3) fn_aktif_kullanici_sube_id() — RLS yardımcı fonksiyonu
-- Ne yapar   : İşlemi yapan kullanıcının personel kaydındaki sube_id'yi
--              döndürür (personel.db_kullanici eşleşmesi). Personel değilse NULL.
--              İşlemi yapan kullanıcı, 04'teki fn_oturum_personeli() ile aynı
--              kuralla bulunur: SET ROLE yapılmışsa o rol, yoksa session_user.
-- Neden SECURITY DEFINER: Şube personelinin personel tablosunda sube_id ve
--              db_kullanici kolonlarına yetkisi yoktur. Fonksiyon sahibinin
--              yetkisiyle okur ve yalnızca tek bir sayı döndürür.
--              Ayrıca personel tablosunda RLS olsaydı politika içinden
--              sorgulanınca sonsuz döngü riskini de ortadan kaldırırdı.
-- Neden içeride current_user değil: SECURITY DEFINER bir fonksiyonun
--              içinde current_user, fonksiyonun SAHİBİDİR (postgres), çağıran
--              değil; eşleşme hiç bulunamazdı.
-- Neden SET ROLE değeri: Ön yüz app_kullanici ile bağlanıp SET LOCAL ROLE
--              personel_ist yapar; session_user app_kullanici kalır. Yalnızca
--              session_user'a bakılsaydı personel_ist ön yüzde hiçbir satır
--              göremezdi. current_setting('role') SECURITY DEFINER içinde
--              değişmez ve taklit edilemez (SET ROLE ve set_config('role')
--              yalnızca geçilebilecek roller için çalışır).
-- Neden parametre almıyor: fn_aktif_kullanici_sube_id(current_user) biçimi
--              politikada da doğru çalışırdı (politika ifadesi sorgulayanın
--              bağlamında hesaplanır). Ama (1) aynı fonksiyonu çağırabilen
--              herkes, istediği kullanıcının şubesini sorgulayabilirdi;
--              (2) SECURITY DEFINER procedure'ler kullanıcıyı parametreyle
--              alamaz (içlerinde current_user sahiptir), onlar için 04'teki
--              kural zaten gerekiyordu. Tek kural iki yerde de kullanılır.
--              Kullanıcı yoksa ya da personel değilse NULL döner; politika
--              hiçbir satır göstermez (güvenli taraf).
-- Güvenlik   : SET search_path = public, pg_temp (06'daki gerekçe).
-- Volatility : STABLE — tek sorgu içinde sonuç değişmez; planlayıcı sorgu
--              başına bir kez hesaplayabilir.
-- İster      : 8, 9; Kural 7
-- -------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_aktif_kullanici_sube_id()
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT p.sube_id
    FROM personel p
    WHERE p.db_kullanici = COALESCE(NULLIF(current_setting('role'), 'none'),
                                    session_user::text);
$$;

COMMENT ON FUNCTION fn_aktif_kullanici_sube_id() IS
'Kural 7 / RLS: işlemi yapan kullanıcının (SET ROLE ile seçilen rol, yoksa session_user) personel kaydındaki şube; personel değilse NULL. SECURITY DEFINER, STABLE, search_path sabit.';


-- =============================================================
-- 4) Fonksiyonlarda PUBLIC'in EXECUTE yetkisini geri al
-- Yeni bir fonksiyonun EXECUTE yetkisi varsayılan olarak PUBLIC'e verilir.
-- Projenin kendi fonksiyonlarında bu yetki geri alınır ve aşağıda rol
-- bazında verilir. (Procedure'lerinki 06'da geri alındı.) btree_gist
-- eklentisinin fonksiyonlarına dokunulmaz.
-- =============================================================
DO $$
DECLARE
    v_imza REGPROCEDURE;
BEGIN
    FOR v_imza IN
        SELECT p.oid::regprocedure
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace
          AND p.prokind = 'f'
          AND NOT EXISTS (SELECT 1 FROM pg_depend d          -- eklentiye ait değil
                          WHERE d.classid = 'pg_proc'::regclass
                            AND d.objid = p.oid AND d.deptype = 'e')
    LOOP
        EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC', v_imza);
    END LOOP;
END
$$;


-- =============================================================
-- 5) View'lar ve RLS: security_invoker — PostgreSQL 15+
-- View'lar varsayılan olarak SAHİBİNİN yetkisiyle çalışır. Sahip süper
-- kullanıcı olduğundan böyle bir view, temel tablolardaki RLS'i atlar:
-- personel_ist bir view üzerinden Ankara'nın kiralamalarını görebilirdi.
-- security_invoker = true olan view ise SORGULAYAN kullanıcının yetkisiyle
-- çalışır; temel tablolarda o kullanıcının yetkisi aranır ve RLS ona göre
-- uygulanır.
--
-- security_invoker = true yapılanlar (şube bazlı süzülmesi gerekenler):
--   v_musait_araclar, v_aktif_kiralamalar, v_geciken_iadeler,
--   v_bakimi_yaklasan_araclar
--   Bunlar müşteri bilgisini v_musteri_maskeli'den aldığı için invoker
--   olsalar da kullanıcının musteri tablosunda yetkisi gerekmez.
--   Bedeli: kullanıcıya kiralama, arac, model, marka, sube, bakim
--   tablolarında SELECT ve personel tablosunda ad/soyad kolonlarında SELECT
--   vermek gerekir. Satırlar RLS ile süzüldüğü için bu, Kural 7'yi bozmaz.
--
-- Sahibinin yetkisiyle çalışmaya devam edenler (bilinçli):
--   v_musteri_maskeli          : Maskeleme sınırıdır. Kullanıcıya musteri
--                                tablosunda yetki vermeden maskeli veri sunar;
--                                invoker olsaydı ham tabloya yetki gerekirdi.
--                                Müşteriler şubeye bağlı değildir, RLS gerekmez.
--   v_musteri_kiralama_gecmisi : Yalnızca yönetici ve uygulama kullanır
--                                (ikisi de tüm şubeleri görür).
--   v_odeme_ozeti, v_sube_aylik_gelir, mv_sube_aylik_gelir :
--                                Muhasebe ve yönetici tüm şubeleri görür;
--                                şube personeline verilmez.
--   Materialized view'da security_invoker seçeneği yoktur; verisi sahibin
--   yetkisiyle REFRESH anında hesaplanır.
-- =============================================================
ALTER VIEW v_musait_araclar          SET (security_invoker = true);
ALTER VIEW v_aktif_kiralamalar       SET (security_invoker = true);
ALTER VIEW v_geciken_iadeler         SET (security_invoker = true);
ALTER VIEW v_bakimi_yaklasan_araclar SET (security_invoker = true);


-- =============================================================
-- 6) Yetkiler (GRANT) — İster 9
-- Not: Bir view'ın içinde çağrılan fonksiyonlar, view'ı sorgulayan
-- kullanıcı tarafından çağrılmış sayılır; view sahibinin yetkisiyle çalışan
-- view'larda da EXECUTE yetkisi sorgulayan kullanıcıda aranır. Bu yüzden
-- v_musteri_maskeli'nin maskeli kolonlarını okuyan rollere fn_maskele_*
-- üzerinde EXECUTE verilir. Kontrol yalnızca planda gerçekten çalışan
-- fonksiyonlar için yapılır: kullanılmayan kolonun fonksiyonu yetki istemez.
-- =============================================================

-- ---- 6a) rol_yonetici: tüm yetkiler ----
-- ALL, PostgreSQL 17'de MAINTAIN'i de içerir: yönetici, sahibi olmadan
-- REFRESH MATERIALIZED VIEW çalıştırabilir.
GRANT ALL ON ALL TABLES    IN SCHEMA public TO rol_yonetici;   -- tablo, view, MV
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO rol_yonetici;
GRANT EXECUTE ON ALL ROUTINES IN SCHEMA public TO rol_yonetici; -- fonksiyon + procedure

-- ---- 6b) rol_sube_personeli ----
-- musteri tablosuna HİÇBİR yetki yok; müşteriyi yalnızca maskeli view'dan görür.
GRANT SELECT ON v_musteri_maskeli, v_musait_araclar, v_aktif_kiralamalar,
                v_geciken_iadeler, v_bakimi_yaklasan_araclar
      TO rol_sube_personeli;
-- Katalog tabloları (arac'ta RLS: yalnızca kendi şubesi)
GRANT SELECT ON arac, model, marka, sube TO rol_sube_personeli;
-- security_invoker view'ların okuduğu tablolar (kiralama'da RLS)
GRANT SELECT ON kiralama, bakim TO rol_sube_personeli;
-- Kolon bazlı: v_aktif_kiralamalar'daki personel adı için. db_kullanici,
-- rol ve işe giriş tarihi görünmez.
GRANT SELECT (personel_id, sube_id, ad, soyad) ON personel TO rol_sube_personeli;
-- Yazma yalnızca procedure'lerle (SECURITY DEFINER, 06)
GRANT EXECUTE ON PROCEDURE sp_kiralama_olustur(INTEGER, INTEGER, INTEGER, DATE, DATE, INTEGER),
                           sp_arac_iade(INTEGER, INTEGER, TEXT, TEXT),
                           sp_kiralama_iptal(INTEGER, TEXT),
                           sp_musteri_ekle(TEXT, TEXT, TEXT, DATE, TEXT, TEXT, DATE, TEXT, INTEGER)
      TO rol_sube_personeli;
GRANT EXECUTE ON FUNCTION fn_maskele_tc(TEXT), fn_maskele_telefon(TEXT), fn_maskele_email(TEXT),
                          fn_gecikme_cezasi(INTEGER, DATE),            -- v_geciken_iadeler
                          fn_arac_musait_mi(INTEGER, DATE, DATE),      -- v_musait_araclar, ön kontrol
                          fn_kiralama_ucreti(INTEGER, DATE, DATE),     -- fiyat teklifi
                          fn_indirim_orani(INTEGER),
                          fn_aktif_kullanici_sube_id()                 -- RLS politikası
      TO rol_sube_personeli;

-- ---- 6c) rol_muhasebe: yalnızca okuma ----
GRANT SELECT ON odeme, v_odeme_ozeti, v_sube_aylik_gelir, mv_sube_aylik_gelir TO rol_muhasebe;
-- Kolon bazlı yetki örneği: kiralama tablosunda yalnızca tutar ve tarih
-- bilgileri. musteri_id, arac_id, personel_id, km'ler görünmez;
-- SELECT * ya da izinsiz bir kolon "permission denied" verir.
GRANT SELECT (kiralama_id, toplam_ucret, ceza_tutari, durum, baslangic, bitis)
      ON kiralama TO rol_muhasebe;
-- fn_maskele_* yetkisi VERİLMEZ: v_odeme_ozeti, v_musteri_maskeli'den yalnızca
-- ad ve soyadı alır; maskeleme fonksiyonları sorgu planına hiç girmez
-- (tests/yetki_testleri.sh ile doğrulandı).

-- ---- 6d) app_kullanici: ön yüzün bağlandığı rol ----
-- Hiçbir tabloya INSERT/UPDATE/DELETE yok; yazma yalnızca procedure'lerle.
-- musteri ve odeme tablolarına doğrudan erişim yok (view'lar üzerinden).
GRANT SELECT ON v_musteri_maskeli, v_musait_araclar, v_aktif_kiralamalar, v_geciken_iadeler,
                v_bakimi_yaklasan_araclar, v_musteri_kiralama_gecmisi, v_odeme_ozeti,
                v_sube_aylik_gelir, mv_sube_aylik_gelir
      TO app_kullanici;
-- security_invoker view'ların okuduğu tablolar ve seçim listeleri için katalog
GRANT SELECT ON arac, model, marka, sube, kiralama, bakim TO app_kullanici;
-- db_kullanici: Ön yüz, giriş yapan demo kullanıcının personel kaydını
-- (sp_kiralama_olustur'a verilecek personel_id, ad, şube) bu eşleşmeyle
-- bulur. Bu kolon şube personeline kapalıdır (meslektaşlarının giriş adlarını
-- görmemeleri için). app_kullanici zaten demo kullanıcılara SET ROLE ile
-- geçebilen güvenilir orta katmandır; bu kolon ona yeni bir şey açmaz.
-- Procedure, verilen personel_id'yi fn_oturum_personeli() ile ayrıca
-- doğrular ("Başka bir personel adına" kontrolü).
GRANT SELECT (personel_id, sube_id, ad, soyad, db_kullanici) ON personel TO app_kullanici;
GRANT EXECUTE ON PROCEDURE sp_kiralama_olustur(INTEGER, INTEGER, INTEGER, DATE, DATE, INTEGER),
                           sp_arac_iade(INTEGER, INTEGER, TEXT, TEXT),
                           sp_kiralama_iptal(INTEGER, TEXT),
                           sp_musteri_ekle(TEXT, TEXT, TEXT, DATE, TEXT, TEXT, DATE, TEXT, INTEGER)
      TO app_kullanici;
GRANT EXECUTE ON FUNCTION fn_maskele_tc(TEXT), fn_maskele_telefon(TEXT), fn_maskele_email(TEXT),
                          fn_gecikme_cezasi(INTEGER, DATE), fn_arac_musait_mi(INTEGER, DATE, DATE),
                          fn_kiralama_ucreti(INTEGER, DATE, DATE), fn_indirim_orani(INTEGER)
      TO app_kullanici;


-- =============================================================
-- 7) Row-Level Security — İster 9 · Kural 7
-- RLS etkin bir tabloda, kendisine uyan bir politika bulunmayan rol HİÇBİR
-- satırı göremez (varsayılan: reddet). Bu yüzden tabloyu okuyan her rol
-- için bir politika tanımlanır. Politikalar yalnızca SELECT içindir;
-- yönetici dışında hiçbir rolün bu tablolara yazma yetkisi yoktur.
-- (Tablo sahibi postgres ve SECURITY DEFINER procedure'ler RLS'ten muaftır;
--  bkz. dosya başı.)
-- =============================================================

ALTER TABLE arac     ENABLE ROW LEVEL SECURITY;
ALTER TABLE kiralama ENABLE ROW LEVEL SECURITY;

-- ---- arac ----
-- Şube personeli yalnızca kendi şubesinin araçlarını görür.
DROP POLICY IF EXISTS pol_arac_sube_personeli ON arac;
CREATE POLICY pol_arac_sube_personeli ON arac
    FOR SELECT TO rol_sube_personeli
    USING (sube_id = fn_aktif_kullanici_sube_id());

-- Yönetici tüm araçları görür ve değiştirebilir.
DROP POLICY IF EXISTS pol_arac_yonetici ON arac;
CREATE POLICY pol_arac_yonetici ON arac
    FOR ALL TO rol_yonetici
    USING (true) WITH CHECK (true);

-- Uygulama tüm şubeleri görür (bkz. docs/yetkilendirme.md, "app_kullanici ve şube").
DROP POLICY IF EXISTS pol_arac_uygulama ON arac;
CREATE POLICY pol_arac_uygulama ON arac
    FOR SELECT TO app_kullanici
    USING (true);

-- ---- kiralama ----
-- Kiralamanın şubesi aracın şubesidir. IN (alt sorgu) biçimi, planlayıcının
-- şubenin araçlarını bir kez bulup (hashed SubPlan) her kiralama satırında
-- yalnızca arac_id'ye bakmasını sağlar. Alt sorgudaki arac tablosuna da
-- RLS uygulanır; sonuç aynıdır (kendi şubesinin araçları).
DROP POLICY IF EXISTS pol_kiralama_sube_personeli ON kiralama;
CREATE POLICY pol_kiralama_sube_personeli ON kiralama
    FOR SELECT TO rol_sube_personeli
    USING (arac_id IN (SELECT a.arac_id FROM arac a
                       WHERE a.sube_id = fn_aktif_kullanici_sube_id()));

DROP POLICY IF EXISTS pol_kiralama_yonetici ON kiralama;
CREATE POLICY pol_kiralama_yonetici ON kiralama
    FOR ALL TO rol_yonetici
    USING (true) WITH CHECK (true);

-- Muhasebe tüm şubelerin kiralamalarını görür (kolon yetkisi 6c ile sınırlı).
DROP POLICY IF EXISTS pol_kiralama_muhasebe ON kiralama;
CREATE POLICY pol_kiralama_muhasebe ON kiralama
    FOR SELECT TO rol_muhasebe
    USING (true);

DROP POLICY IF EXISTS pol_kiralama_uygulama ON kiralama;
CREATE POLICY pol_kiralama_uygulama ON kiralama
    FOR SELECT TO app_kullanici
    USING (true);

RESET client_min_messages;
