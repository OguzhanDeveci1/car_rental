import "server-only";

import type { Islem } from "@/lib/db";

// Gösterge paneli sorguları. Her KPI ayrı bir işlemde (withRole) çalışır:
// bir rolün erişemediği view (örn. muhasebe → v_aktif_kiralamalar) yalnızca
// o kartı etkiler, işlemin geri kalanını bozmaz.

export interface AktifOzet {
  aktif: number;
  geciken: number;
}

/** v_aktif_kiralamalar — RLS ile şube personeli yalnızca kendi şubesini sayar. */
export function aktifKiralamaOzeti(t: Islem) {
  return t.tekSatir<AktifOzet>(`
    SELECT count(*)                         AS aktif,
           count(*) FILTER (WHERE gecikmis) AS geciken
    FROM v_aktif_kiralamalar
  `);
}

/** v_musait_araclar */
export async function musaitAracSayisi(t: Islem): Promise<number> {
  const s = await t.tekSatir<{ n: number }>(`SELECT count(*) AS n FROM v_musait_araclar`);
  return s?.n ?? 0;
}

export interface BakimOzet {
  toplam: number;
  gecikmis: number;
}

/** v_bakimi_yaklasan_araclar (Kural 9) */
export function bakimOzeti(t: Islem) {
  return t.tekSatir<BakimOzet>(`
    SELECT count(*)                                         AS toplam,
           count(*) FILTER (WHERE bakim_durumu = 'gecikmiş') AS gecikmis
    FROM v_bakimi_yaklasan_araclar
  `);
}

export interface GecikenKisa {
  kiralama_id: number;
  plaka: string;
  marka_model: string;
  musteri_ad_soyad: string;
  sube_adi: string;
  gecikme_gun: number;
  tahmini_ceza: number;
}

/** v_geciken_iadeler: en çok geciken 5 kayıt */
export function enCokGecikenler(t: Islem) {
  return t.sorgu<GecikenKisa>(`
    SELECT kiralama_id, plaka, marka_model, musteri_ad_soyad, sube_adi, gecikme_gun, tahmini_ceza
    FROM v_geciken_iadeler
    ORDER BY gecikme_gun DESC, kiralama_id
    LIMIT 5
  `);
}

export interface AylikGelirSatiri {
  sube_id: number;
  sube_adi: string;
  ay: string; // 'YYYY-MM-DD' (ayın ilk günü)
  kiralama_sayisi: number;
  toplam_gelir: number;
}

/** mv_sube_aylik_gelir: son 12 ay (bu ay dahil), şube × ay */
export function son12AyGelir(t: Islem) {
  return t.sorgu<AylikGelirSatiri>(`
    SELECT sube_id, sube_adi, ay, kiralama_sayisi, toplam_gelir
    FROM mv_sube_aylik_gelir
    -- Tamamlanmış son 12 ay: içinde bulunulan ay yarım olduğu için grafikte
    -- düşüş gibi görünürdü; bu ayın geliri ayrı bir KPI'da gösterilir.
    WHERE ay >= date_trunc('month', current_date) - INTERVAL '12 months'
      AND ay <  date_trunc('month', current_date)
    ORDER BY ay, sube_id
  `);
}

export interface BuAyGelir {
  bu_ay: number;
  gecen_ay: number;
}

/** mv_sube_aylik_gelir: bu ayın ve geçen ayın toplam geliri */
export function buAyinGeliri(t: Islem) {
  return t.tekSatir<BuAyGelir>(`
    SELECT COALESCE(sum(toplam_gelir) FILTER (WHERE ay = date_trunc('month', current_date)), 0)                       AS bu_ay,
           COALESCE(sum(toplam_gelir) FILTER (WHERE ay = date_trunc('month', current_date) - INTERVAL '1 month'), 0) AS gecen_ay
    FROM mv_sube_aylik_gelir
  `);
}

export interface BakiyeOzet {
  adet: number;
  tutar: number;
}

/** v_odeme_ozeti: bakiyesi kalan (ödemesi eksik) kiralamalar */
export function bakiyeOzeti(t: Islem) {
  return t.tekSatir<BakiyeOzet>(`
    SELECT count(*)                       AS adet,
           COALESCE(sum(kalan_bakiye), 0) AS tutar
    FROM v_odeme_ozeti
    WHERE kalan_bakiye > 0
  `);
}

/** v_geciken_iadeler: geciken iade sayısı */
export async function gecikenSayisi(t: Islem): Promise<number> {
  const s = await t.tekSatir<{ n: number }>(`SELECT count(*) AS n FROM v_geciken_iadeler`);
  return s?.n ?? 0;
}
