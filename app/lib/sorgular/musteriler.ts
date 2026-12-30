import "server-only";

import type { Islem } from "@/lib/db";
import type { MusteriGirdisi } from "@/lib/semalar";

export interface MaskeliMusteri {
  musteri_id: number;
  ad: string;
  soyad: string;
  tc_no_maskeli: string;
  telefon_maskeli: string;
  email_maskeli: string | null;
  ehliyet_no: string;
  yas: number;
  ehliyet_yili: number;
  kiralayabilir: boolean;
  kayit_tarihi: string;
}

/** LIKE özel karakterlerini kaçırır (kullanıcının yazdığı % ve _ joker olmasın). */
export function likeKacir(metin: string): string {
  // \ , % ve _ karakterlerinin önüne \ eklenir (PostgreSQL LIKE varsayılan kaçış karakteri).
  return metin.replace(/[\\%_]/g, "\\$&");
}

/**
 * v_musteri_maskeli üzerinden ad/soyad araması (sahibinin yetkisiyle çalışan
 * maskeli view; personelin musteri tablosuna yetkisi yoktur).
 */
export function maskeliMusteriAra(t: Islem, arama: string, limit = 20) {
  return t.sorgu<MaskeliMusteri>(
    `
    SELECT musteri_id, ad, soyad, tc_no_maskeli, telefon_maskeli, email_maskeli, ehliyet_no,
           yas, ehliyet_yili, kiralayabilir, kayit_tarihi
    FROM v_musteri_maskeli
    WHERE ($1 = '' OR (ad || ' ' || soyad) ILIKE '%' || $1 || '%')
    ORDER BY soyad, ad, musteri_id
    LIMIT $2
    `,
    [likeKacir(arama.trim()), limit],
  );
}

export interface MusteriGecmisi {
  musteri_id: number;
  kiralama_sayisi: number;
  iptal_sayisi: number;
  toplam_harcama: number;
  son_kiralama_tarihi: string | null;
  en_cok_segment: string | null;
}

/** v_musteri_kiralama_gecmisi (yalnızca yönetici: sahibinin yetkisiyle çalışan view) */
export function musteriGecmisi(t: Islem, musteriId: number) {
  return t.tekSatir<MusteriGecmisi>(
    `SELECT musteri_id, kiralama_sayisi, iptal_sayisi, toplam_harcama, son_kiralama_tarihi, en_cok_segment
     FROM v_musteri_kiralama_gecmisi WHERE musteri_id = $1`,
    [musteriId],
  );
}

/** v_musteri_maskeli: tek müşteri */
export function maskeliMusteri(t: Islem, musteriId: number) {
  return t.tekSatir<MaskeliMusteri>(
    `SELECT musteri_id, ad, soyad, tc_no_maskeli, telefon_maskeli, email_maskeli, ehliyet_no,
            yas, ehliyet_yili, kiralayabilir, kayit_tarihi
     FROM v_musteri_maskeli WHERE musteri_id = $1`,
    [musteriId],
  );
}

export interface HamMusteri {
  tc_no: string;
  telefon: string;
  email: string | null;
  ehliyet_no: string;
  dogum_tarihi: string;
  ehliyet_tarihi: string;
}

/**
 * musteri tablosundan maskesiz kayıt. Yalnızca rol_yonetici'nin bu tabloda
 * SELECT yetkisi vardır; başka bir rol çağırırsa veritabanı 42501 döndürür.
 */
export function hamMusteri(t: Islem, musteriId: number) {
  return t.tekSatir<HamMusteri>(
    `SELECT tc_no, telefon, email, ehliyet_no, dogum_tarihi, ehliyet_tarihi
     FROM musteri WHERE musteri_id = $1`,
    [musteriId],
  );
}

/** Toplam müşteri sayısı (v_musteri_maskeli) */
export async function musteriSayisi(t: Islem): Promise<number> {
  return (await t.tekSatir<{ n: number }>(`SELECT count(*) AS n FROM v_musteri_maskeli`))?.n ?? 0;
}

/**
 * CALL sp_musteri_ekle — personelin musteri tablosunda yetkisi yoktur; kayıt
 * yalnızca bu SECURITY DEFINER procedure ile eklenir.
 */
export async function musteriEkle(t: Islem, m: MusteriGirdisi): Promise<number> {
  const s = await t.tekSatir<{ p_musteri_id: number }>(
    `CALL sp_musteri_ekle($1, $2, $3, $4::date, $5, $6, $7::date, $8, NULL)`,
    [m.tcNo, m.ad, m.soyad, m.dogumTarihi, m.telefon, m.ehliyetNo, m.ehliyetTarihi, m.email || null],
  );
  if (!s) throw new Error("Procedure müşteri numarası döndürmedi.");
  return s.p_musteri_id;
}
