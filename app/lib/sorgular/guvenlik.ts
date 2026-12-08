import "server-only";

import { denemeOlarak, withRole } from "@/lib/db";
import { hatayiCevir } from "@/lib/hatalar";
import type { DemoKullanici } from "@/lib/auth/kullanicilar";

// /guvenlik-demo sorguları. Hepsi SABİT metinlerdir: kullanıcıdan SQL
// alınmaz, yalnızca C bölümünde sorguyu hangi demo kullanıcının (beyaz
// liste) çalıştıracağı seçilir. Her deneme ayrı bir işlemde, kullanıcının
// rolüyle çalışır ve sonunda HER ZAMAN geri alınır (denemeOlarak).

export const SORGU = {
  maskesiz: `SELECT musteri_id, ad, soyad, tc_no, telefon, email
FROM musteri
ORDER BY musteri_id
LIMIT 5;`,
  maskeli: `SELECT musteri_id, ad, soyad, tc_no_maskeli, telefon_maskeli, email_maskeli
FROM v_musteri_maskeli
ORDER BY musteri_id
LIMIT 5;`,
  rlsKimlik: `SELECT current_user AS rol, fn_aktif_kullanici_sube_id() AS sube_id;`,
  rlsSayim: `SELECT sube_adi, count(*) AS aktif_kiralama
FROM v_aktif_kiralamalar
GROUP BY sube_adi
ORDER BY sube_adi;`,
  yetkiSelect: `SELECT * FROM musteri LIMIT 1;`,
  yetkiInsert: `INSERT INTO kiralama
  (arac_id, musteri_id, personel_id, baslangic, bitis,
   baslangic_km, gunluk_ucret, toplam_ucret)
VALUES (1, 1, 1, current_date + 200, current_date + 203, 0, 1000, 3000)
RETURNING kiralama_id, durum;`,
} as const;

export type SorguAdi = keyof typeof SORGU;

export type Deneme =
  | { ok: true; kolonlar: string[]; satirlar: Record<string, unknown>[] }
  | { ok: false; kod?: string; mesaj: string };

/** Sabit bir sorguyu kullanıcının rolüyle çalıştırır; işlem her zaman geri alınır. */
export async function dene(kullanici: DemoKullanici, ad: SorguAdi): Promise<Deneme> {
  try {
    const satirlar = await denemeOlarak(kullanici, (t) => t.sorgu<Record<string, unknown>>(SORGU[ad]));
    return { ok: true, kolonlar: satirlar[0] ? Object.keys(satirlar[0]) : [], satirlar };
  } catch (e) {
    const h = hatayiCevir(e);
    return { ok: false, kod: h.kod, mesaj: h.teknik ?? h.mesaj };
  }
}

/** RLS bölümü: kimlik ve şube sayımı aynı işlemde (yalnızca okuma). */
export async function rlsGorunumu(kullanici: DemoKullanici) {
  try {
    return await withRole(kullanici, async (t) => ({
      ok: true as const,
      kimlik: await t.tekSatir<{ rol: string; sube_id: number | null }>(SORGU.rlsKimlik),
      sayim: await t.sorgu<{ sube_adi: string; aktif_kiralama: number }>(SORGU.rlsSayim),
    }));
  } catch (e) {
    const h = hatayiCevir(e);
    return { ok: false as const, kod: h.kod, mesaj: h.teknik ?? h.mesaj };
  }
}
