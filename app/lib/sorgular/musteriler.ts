import "server-only";

import type { Islem } from "@/lib/db";

export interface MaskeliMusteri {
  musteri_id: number;
  ad: string;
  soyad: string;
  tc_no_maskeli: string;
  telefon_maskeli: string;
  email_maskeli: string;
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
