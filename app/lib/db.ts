import "server-only";

import { Pool, types, type PoolClient, type QueryResultRow } from "pg";
import { demoKullaniciMi, type DemoKullanici } from "./auth/kullanicilar";

// =============================================================
// Veritabanı bağlantısı — YALNIZCA SUNUCUDA
//
// Uygulama veritabanına her zaman tek bir rolle bağlanır: app_kullanici.
// Giriş yapan demo kullanıcının yetkileri her işlemde şöyle uygulanır:
//
//   BEGIN;
//   SET LOCAL ROLE "personel_ist";   -- beyaz listeden, escape edilmiş
//   ... sorgular ...                 -- yetki, maskeleme ve RLS bu role göre
//   COMMIT;                          -- SET LOCAL işlem bitince geri alınır
//
// Böylece güvenlik ön yüzde değil veritabanında uygulanır. Havuzdaki
// bağlantı işlem bitince yeniden app_kullanici olur; bir isteğin rolü
// başka bir isteğe taşınmaz.
// =============================================================

// --- Tip dönüşümleri ---
// DATE: JavaScript Date'e çevrilmez, 'YYYY-MM-DD' metni olarak kalır.
// (Date'e çevirmek sunucunun saat dilimine göre bir gün kaydırabilir.)
types.setTypeParser(types.builtins.DATE, (v) => v);
// NUMERIC: para ve oranlar. Değerler ekranda gösterilecek büyüklükte
// (NUMERIC(10,2)); number'a çevirmek güvenlidir.
types.setTypeParser(types.builtins.NUMERIC, (v) => Number(v));
// BIGINT: count(*) sonuçları.
types.setTypeParser(types.builtins.INT8, (v) => Number(v));

function havuzOlustur(): Pool {
  return new Pool({
    host: process.env.POSTGRES_HOST ?? "localhost",
    port: Number(process.env.POSTGRES_PORT ?? 5432),
    database: process.env.POSTGRES_DB ?? "arac_kiralama",
    user: process.env.APP_DB_USER ?? "app_kullanici",
    password: process.env.APP_DB_PASSWORD ?? process.env.DEMO_SIFRE ?? "gelistirme",
    application_name: "arac_kiralama_onyuz",
    max: 10,
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 5_000,
  });
}

// Geliştirme modunda modüller yeniden yüklendiğinde havuz çoğalmasın.
const globalIcin = globalThis as unknown as { aracKiralamaHavuzu?: Pool };
const havuz = globalIcin.aracKiralamaHavuzu ?? havuzOlustur();
if (process.env.NODE_ENV !== "production") globalIcin.aracKiralamaHavuzu = havuz;

/** Bir işlem (transaction) içindeki sorgu arayüzü. */
export interface Islem {
  /** Parametreli sorgu: değerler her zaman $1, $2 ... ile gönderilir. */
  sorgu<T extends QueryResultRow>(sql: string, parametreler?: unknown[]): Promise<T[]>;
  /** Tek satır döndürmesi beklenen sorgu (yoksa null). */
  tekSatir<T extends QueryResultRow>(sql: string, parametreler?: unknown[]): Promise<T | null>;
  /** Procedure'lerin RAISE NOTICE ile verdiği bilgi mesajları (sırasıyla). */
  readonly bildirimler: readonly string[];
}

async function islemIcinde<T>(
  rol: DemoKullanici | null,
  is: (islem: Islem) => Promise<T>,
  geriAl = false,
): Promise<T> {
  const istemci: PoolClient = await havuz.connect();
  const bildirimler: string[] = [];
  const bildirimDinleyici = (m: { message?: string }) => {
    if (m.message) bildirimler.push(m.message);
  };
  istemci.on("notice", bildirimDinleyici);

  let baglantiBozuk = false;
  try {
    await istemci.query("BEGIN");
    // Uzun süren bir sorgu bağlantıyı kilitlemesin.
    await istemci.query("SET LOCAL statement_timeout = '15s'");
    if (rol !== null) {
      // Rol adı parametre olarak gönderilemez (SET bir yardımcı komuttur),
      // bu yüzden: (1) yalnızca beyaz listedeki adlar kabul edilir,
      // (2) ad yine de pg'nin escapeIdentifier'ı ile tırnaklanır.
      if (!demoKullaniciMi(rol)) throw new Error("Geçersiz kullanıcı.");
      await istemci.query(`SET LOCAL ROLE ${istemci.escapeIdentifier(rol)}`);
    }

    const islem: Islem = {
      async sorgu<R extends QueryResultRow>(sql: string, parametreler: unknown[] = []): Promise<R[]> {
        const sonuc = await istemci.query<R>(sql, parametreler);
        return sonuc.rows;
      },
      async tekSatir<R extends QueryResultRow>(sql: string, parametreler: unknown[] = []): Promise<R | null> {
        const sonuc = await istemci.query<R>(sql, parametreler);
        return sonuc.rows[0] ?? null;
      },
      bildirimler,
    };

    const sonuc = await is(islem);
    await istemci.query(geriAl ? "ROLLBACK" : "COMMIT");
    return sonuc;
  } catch (hata) {
    try {
      await istemci.query("ROLLBACK");
    } catch {
      baglantiBozuk = true;
    }
    throw hata;
  } finally {
    istemci.off("notice", bildirimDinleyici);
    // Bağlantı bozulduysa havuza geri koyma, kapat.
    istemci.release(baglantiBozuk);
  }
}

/**
 * Giriş yapan demo kullanıcının veritabanı yetkileriyle çalışır.
 * BEGIN → SET LOCAL ROLE <kullanıcı> → sorgular → COMMIT (hata: ROLLBACK).
 */
export function withRole<T>(kullanici: DemoKullanici, is: (islem: Islem) => Promise<T>): Promise<T> {
  return islemIcinde(kullanici, is);
}

/**
 * SET ROLE YAPMADAN, app_kullanici'nin kendi yetkileriyle çalışır.
 * Yalnızca giriş öncesi bilgiler (demo kullanıcıların personel kaydı) için
 * kullanılır. app_kullanici hiçbir tabloya yazamaz; musteri ve odeme'ye
 * erişemez (sql/08).
 */
export function uygulamaOlarak<T>(is: (islem: Islem) => Promise<T>): Promise<T> {
  return islemIcinde(null, is);
}

/**
 * Kullanıcının rolüyle çalışır ama işlem HER ZAMAN geri alınır (ROLLBACK).
 * Yalnızca güvenlik gösteriminde kullanılır: yetkisi olan bir rol (örn.
 * yönetici) için "INSERT INTO kiralama" denemesi başarılı olsa bile
 * veritabanında iz bırakmaz.
 */
export function denemeOlarak<T>(kullanici: DemoKullanici, is: (islem: Islem) => Promise<T>): Promise<T> {
  return islemIcinde(kullanici, is, true);
}
