import "server-only";

import type { Islem } from "@/lib/db";

export const SEGMENTLER = ["ekonomi", "orta", "premium", "suv"] as const;
export const YAKIT_TIPLERI = ["benzin", "dizel", "hibrit", "elektrik"] as const;
export const VITESLER = ["manuel", "otomatik"] as const;

export interface AracFiltresi {
  subeId?: number;
  baslangic?: string; // YYYY-MM-DD
  bitis?: string;
  segment?: (typeof SEGMENTLER)[number];
  yakit?: (typeof YAKIT_TIPLERI)[number];
  vites?: (typeof VITESLER)[number];
  enAzUcret?: number;
  enCokUcret?: number;
}

export interface MusaitArac {
  arac_id: number;
  plaka: string;
  marka: string;
  model: string;
  segment: (typeof SEGMENTLER)[number];
  yakit_tipi: (typeof YAKIT_TIPLERI)[number];
  vites: (typeof VITESLER)[number];
  model_yili: number;
  km: number;
  gunluk_ucret: number;
  sube_id: number;
  sube_adi: string;
  il: string;
  /** Tarih seçildiyse fn_arac_musait_mi sonucu; seçilmediyse null */
  tarihte_musait: boolean | null;
  /** Tarih seçildiyse fn_kiralama_ucreti (indirim uygulanmış toplam) */
  toplam_ucret: number | null;
  /** Tarih seçildiyse fn_indirim_orani(gün) — 0, 0.10 ya da 0.20 */
  indirim_orani: number | null;
}

/**
 * v_musait_araclar (bugün müsait araçlar; RLS ile şube personeli yalnızca
 * kendi şubesi) + tarih seçildiyse her araç için fn_arac_musait_mi ve
 * fn_kiralama_ucreti. Tüm filtreler parametreli; boş filtre NULL gönderilir.
 */
export function musaitAraclariAra(t: Islem, f: AracFiltresi) {
  return t.sorgu<MusaitArac>(
    `
    SELECT v.arac_id, v.plaka, v.marka, v.model, v.segment, v.yakit_tipi, v.vites,
           v.model_yili, v.km, v.gunluk_ucret, v.sube_id, v.sube_adi, v.il,
           CASE WHEN $1::date IS NULL THEN NULL
                ELSE fn_arac_musait_mi(v.arac_id, $1::date, $2::date) END      AS tarihte_musait,
           CASE WHEN $1::date IS NULL THEN NULL
                ELSE fn_kiralama_ucreti(v.arac_id, $1::date, $2::date) END     AS toplam_ucret,
           CASE WHEN $1::date IS NULL THEN NULL
                ELSE fn_indirim_orani($2::date - $1::date) END                 AS indirim_orani
    FROM v_musait_araclar v
    WHERE ($3::int     IS NULL OR v.sube_id = $3)
      AND ($4::text    IS NULL OR v.segment = $4)
      AND ($5::text    IS NULL OR v.yakit_tipi = $5)
      AND ($6::text    IS NULL OR v.vites = $6)
      AND ($7::numeric IS NULL OR v.gunluk_ucret >= $7)
      AND ($8::numeric IS NULL OR v.gunluk_ucret <= $8)
    ORDER BY tarihte_musait DESC NULLS LAST, v.gunluk_ucret, v.plaka
    `,
    [
      f.baslangic ?? null,
      f.bitis ?? null,
      f.subeId ?? null,
      f.segment ?? null,
      f.yakit ?? null,
      f.vites ?? null,
      f.enAzUcret ?? null,
      f.enCokUcret ?? null,
    ],
  );
}

export interface SubeSecenegi {
  sube_id: number;
  ad: string;
}

/** sube tablosu (filtre seçenekleri). Şube personeli için RLS yok ama
 *  araç listesi zaten kendi şubesiyle sınırlıdır. */
export function subeler(t: Islem) {
  return t.sorgu<SubeSecenegi>(`SELECT sube_id, ad FROM sube ORDER BY sube_id`);
}

export interface AracFiyatAraligi {
  en_az: number;
  en_cok: number;
}

export function fiyatAraligi(t: Islem) {
  return t.tekSatir<AracFiyatAraligi>(
    `SELECT COALESCE(min(gunluk_ucret), 0) AS en_az, COALESCE(max(gunluk_ucret), 0) AS en_cok FROM v_musait_araclar`,
  );
}

export interface AracOnizleme {
  arac_id: number;
  plaka: string;
  marka_model: string;
  segment: string;
  sube_adi: string;
  gunluk_ucret: number;
  durum: string;
  tarihte_musait: boolean;
  toplam_ucret: number;
  indirim_orani: number;
  gun: number;
}

/**
 * Sihirbaz 1. adım: seçilen aracın seçilen tarihlerdeki müsaitliği ve
 * fiyatı. arac tablosu RLS'lidir: başka şubenin aracı satır döndürmez.
 */
export function aracOnizleme(t: Islem, aracId: number, baslangic: string, bitis: string) {
  return t.tekSatir<AracOnizleme>(
    `
    SELECT a.arac_id, a.plaka, ma.ad || ' ' || mo.ad AS marka_model, mo.segment, s.ad AS sube_adi,
           a.gunluk_ucret, a.durum,
           fn_arac_musait_mi(a.arac_id, $2::date, $3::date)  AS tarihte_musait,
           fn_kiralama_ucreti(a.arac_id, $2::date, $3::date) AS toplam_ucret,
           fn_indirim_orani($3::date - $2::date)             AS indirim_orani,
           $3::date - $2::date                               AS gun
    FROM arac a
    JOIN model mo ON mo.model_id = a.model_id
    JOIN marka ma ON ma.marka_id = mo.marka_id
    JOIN sube  s  ON s.sube_id   = a.sube_id
    WHERE a.arac_id = $1
    `,
    [aracId, baslangic, bitis],
  );
}

export interface AracSecenegi {
  arac_id: number;
  plaka: string;
  marka_model: string;
  segment: string;
  gunluk_ucret: number;
  sube_adi: string;
}

/** Sihirbaz araç listesi: v_musait_araclar (RLS'li). */
export function aracSecenekleri(t: Islem) {
  return t.sorgu<AracSecenegi>(`
    SELECT arac_id, plaka, marka || ' ' || model AS marka_model, segment, gunluk_ucret, sube_adi
    FROM v_musait_araclar
    ORDER BY sube_adi, marka, model, plaka
  `);
}
