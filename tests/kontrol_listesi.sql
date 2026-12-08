-- =============================================================
-- Araç Kiralama Sistemi — Ders isteri kontrol listesi sorguları
-- docs/kontrol_listesi.md'deki sayılar bu sorgulardan alınır.
-- Çalıştırma:
--   Get-Content tests\kontrol_listesi.sql | docker compose exec -T db psql -X -q -U postgres -d arac_kiralama
--   (Git Bash: docker compose exec -T db psql -X -q -U postgres -d arac_kiralama < tests/kontrol_listesi.sql)
-- Yalnızca katalog okur (information_schema, pg_catalog); veri değiştirmez.
-- Eklenti nesneleri (btree_gist) sayılmaz.
-- =============================================================
\pset footer off

\echo ''
\echo '=== İster 1: Tablolar (hedef ≥ 6) ==='
SELECT count(*) AS tablo_sayisi,
       string_agg(table_name, ', ' ORDER BY table_name) AS tablolar
FROM information_schema.tables
WHERE table_schema = 'public' AND table_type = 'BASE TABLE';

\echo ''
\echo '=== İster 3-4: Kısıtlar (hedef ≥ 5 kısıt, ≥ 3 tür) ==='
SELECT CASE c.contype WHEN 'p' THEN 'PRIMARY KEY' WHEN 'f' THEN 'FOREIGN KEY'
                      WHEN 'u' THEN 'UNIQUE'      WHEN 'c' THEN 'CHECK'
                      WHEN 'x' THEN 'EXCLUDE' END AS tur,
       count(*) AS adet
FROM pg_constraint c
JOIN pg_class t ON t.oid = c.conrelid
WHERE t.relnamespace = 'public'::regnamespace
GROUP BY 1 ORDER BY 2 DESC;

SELECT count(*) AS toplam_kisit, count(DISTINCT contype) AS tur_sayisi,
       bool_and(conname ~ '^(pk|fk|uq|chk|ex)_') AS hepsi_onekli
FROM pg_constraint c
JOIN pg_class t ON t.oid = c.conrelid
WHERE t.relnamespace = 'public'::regnamespace;

-- NOT NULL ve DEFAULT (PostgreSQL 17'de pg_constraint'te değil, kolon özelliği)
SELECT count(*) FILTER (WHERE c.is_nullable = 'NO')                                  AS not_null_kolon,
       count(*) FILTER (WHERE c.column_default IS NOT NULL AND c.is_identity = 'NO') AS default_kolon,
       count(*) FILTER (WHERE c.is_identity = 'YES')                                  AS identity_kolon
FROM information_schema.columns c
JOIN information_schema.tables t USING (table_schema, table_name)
WHERE c.table_schema = 'public' AND t.table_type = 'BASE TABLE';

-- FK silme/güncelleme kuralları (r = RESTRICT, a = NO ACTION)
SELECT confdeltype AS on_delete, confupdtype AS on_update, count(*) AS fk
FROM pg_constraint
WHERE contype = 'f' AND connamespace = 'public'::regnamespace
GROUP BY 1, 2;

\echo ''
\echo '=== İster 5: Index türleri ==='
SELECT am.amname AS yontem,
       CASE WHEN con.contype = 'p' THEN 'PK (kısıt)'
            WHEN con.contype = 'u' THEN 'UNIQUE (kısıt)'
            WHEN con.contype = 'x' THEN 'EXCLUDE (kısıt)'
            WHEN i.indisunique     THEN 'unique index (MV)'
            WHEN i.indpred IS NOT NULL THEN 'partial'
            WHEN i.indnatts > 1    THEN 'composite'
            ELSE 'tek kolon' END AS tur,
       count(*) AS adet,
       string_agg(ix.relname, ', ' ORDER BY ix.relname) AS adlar
FROM pg_index i
JOIN pg_class ix ON ix.oid = i.indexrelid
JOIN pg_am am    ON am.oid = ix.relam
LEFT JOIN pg_constraint con ON con.conindid = i.indexrelid AND con.contype IN ('p', 'u', 'x')
WHERE ix.relnamespace = 'public'::regnamespace
GROUP BY 1, 2 ORDER BY 3 DESC;

SELECT count(*) AS toplam_index FROM pg_indexes WHERE schemaname = 'public';

\echo ''
\echo '=== İster 5, 7: View (hedef ≥ 5) ve materialized view ==='
SELECT c.relname AS ad,
       CASE c.relkind WHEN 'v' THEN 'view' WHEN 'm' THEN 'materialized view' END AS tur,
       COALESCE((SELECT option_value FROM pg_options_to_table(c.reloptions) WHERE option_name = 'security_invoker'), 'false') AS security_invoker,
       COALESCE((SELECT option_value FROM pg_options_to_table(c.reloptions) WHERE option_name = 'security_barrier'), 'false') AS security_barrier
FROM pg_class c
WHERE c.relnamespace = 'public'::regnamespace AND c.relkind IN ('v', 'm')
ORDER BY c.relkind DESC, c.relname;

\echo ''
\echo '=== İster 6, 8: Procedure (hedef ≥ 2) ve kullanıcı tanımlı fonksiyon (hedef ≥ 2) ==='
SELECT CASE p.prokind WHEN 'p' THEN 'procedure' WHEN 'f' THEN 'fonksiyon' END AS tur,
       p.proname AS ad,
       pg_get_function_identity_arguments(p.oid) AS parametreler,
       CASE WHEN p.prosecdef THEN 'DEFINER' ELSE 'INVOKER' END AS guvenlik,
       CASE p.provolatile WHEN 'i' THEN 'IMMUTABLE' WHEN 's' THEN 'STABLE' ELSE 'VOLATILE' END AS volatility
FROM pg_proc p
WHERE p.pronamespace = 'public'::regnamespace
  AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = p.oid AND d.deptype = 'e')
ORDER BY 1 DESC, 2;

SELECT count(*) FILTER (WHERE prokind = 'p') AS procedure_sayisi,
       count(*) FILTER (WHERE prokind = 'f') AS fonksiyon_sayisi
FROM pg_proc p
WHERE p.pronamespace = 'public'::regnamespace
  AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = p.oid AND d.deptype = 'e');

\echo ''
\echo '=== İster 9: Roller ve üyelikler ==='
SELECT u.rolname AS kullanici, u.rolcanlogin AS login, g.rolname AS uye_oldugu_rol,
       m.inherit_option AS inherit, m.set_option AS set_role
FROM pg_roles u
LEFT JOIN pg_auth_members m ON m.member = u.oid
LEFT JOIN pg_roles g ON g.oid = m.roleid
WHERE u.rolname IN ('rol_yonetici', 'rol_sube_personeli', 'rol_muhasebe', 'app_kullanici',
                    'yonetici1', 'personel_ist', 'personel_ank', 'muhasebe1')
ORDER BY u.rolcanlogin, u.rolname, g.rolname;

\echo ''
\echo '=== İster 9: Nesne yetkileri (rol başına) ==='
SELECT grantee AS rol, count(DISTINCT table_name) AS nesne,
       string_agg(DISTINCT privilege_type, ', ') AS yetkiler
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND grantee IN ('rol_yonetici', 'rol_sube_personeli', 'rol_muhasebe', 'app_kullanici')
GROUP BY 1 ORDER BY 1;

-- Kolon bazlı yetkiler (yalnızca tablonun tamamına yetki olmayanlar)
SELECT grantee AS rol, table_name AS tablo, string_agg(column_name, ', ' ORDER BY column_name) AS kolonlar
FROM information_schema.column_privileges cp
WHERE table_schema = 'public'
  AND grantee IN ('rol_sube_personeli', 'rol_muhasebe', 'app_kullanici')
  AND NOT EXISTS (SELECT 1 FROM information_schema.role_table_grants g
                  WHERE g.grantee = cp.grantee AND g.table_name = cp.table_name AND g.privilege_type = 'SELECT')
GROUP BY 1, 2 ORDER BY 1, 2;

-- musteri tablosuna yetkisi olan roller (yalnızca yönetici olmalı)
SELECT r AS rol, has_table_privilege(r, 'musteri', 'SELECT') AS musteri_select
FROM unnest(ARRAY['rol_yonetici', 'rol_sube_personeli', 'rol_muhasebe', 'app_kullanici']) AS r;

-- EXECUTE yetkileri
SELECT p.proname AS nesne,
       string_agg(r, ', ' ORDER BY r) FILTER (WHERE has_function_privilege(r, p.oid, 'EXECUTE')) AS execute_yetkisi_olan
FROM pg_proc p
CROSS JOIN unnest(ARRAY['rol_yonetici', 'rol_sube_personeli', 'rol_muhasebe', 'app_kullanici']) AS r
WHERE p.pronamespace = 'public'::regnamespace
  AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = p.oid AND d.deptype = 'e')
GROUP BY 1 ORDER BY 1;

\echo ''
\echo '=== İster 9: RLS ==='
SELECT relname AS tablo, relrowsecurity AS rls_etkin
FROM pg_class
WHERE relnamespace = 'public'::regnamespace AND relkind = 'r'
ORDER BY relrowsecurity DESC, relname;

SELECT tablename AS tablo, policyname AS politika, cmd AS komut, roles::text AS roller, qual AS kosul
FROM pg_policies
ORDER BY 1, 2;
