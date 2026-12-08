import type { Islem } from "@/lib/db";
import type { AylikGelirSatiri } from "./panel";

// Raporlar: mv_sube_aylik_gelir (materialized view) ve v_odeme_ozeti.
// Erişim: rol_yonetici ve rol_muhasebe (sql/08). Şube personeli okuyamaz.

/** Tamamlanmış son 12 ay + içinde bulunulan ay (ayrı işaretlenir) */
export function raporAylari(t: Islem) {
  return t.sorgu<AylikGelirSatiri & { ort_kiralama_suresi: number }>(`
    SELECT sube_id, sube_adi, ay, kiralama_sayisi, toplam_gelir, ort_kiralama_suresi
    FROM mv_sube_aylik_gelir
    WHERE ay >= date_trunc('month', current_date) - INTERVAL '12 months'
    ORDER BY ay, sube_id
  `);
}

/** CSV dışa aktarma: MV'nin tamamı */
export function tumAylikGelir(t: Islem) {
  return t.sorgu<AylikGelirSatiri & { ort_kiralama_suresi: number; ort_gunluk_ucret: number }>(`
    SELECT sube_id, sube_adi, ay, kiralama_sayisi, toplam_gelir, ort_kiralama_suresi, ort_gunluk_ucret
    FROM mv_sube_aylik_gelir
    ORDER BY ay, sube_id
  `);
}

export interface Bakiye {
  kiralama_id: number;
  kiralama_durumu: string;
  sube_adi: string;
  plaka: string;
  musteri_ad_soyad: string;
  baslangic: string;
  beklenen_tutar: number;
  odenen_tutar: number;
  kalan_bakiye: number;
}

/** v_odeme_ozeti: ödemesi eksik kiralamalar (en büyük bakiye önce) */
export function bakiyeler(t: Islem) {
  return t.sorgu<Bakiye>(`
    SELECT kiralama_id, kiralama_durumu, sube_adi, plaka, musteri_ad_soyad, baslangic,
           beklenen_tutar, odenen_tutar, kalan_bakiye
    FROM v_odeme_ozeti
    WHERE kalan_bakiye > 0
    ORDER BY kalan_bakiye DESC
  `);
}

/**
 * MV'yi yeniler. CONCURRENTLY: yenileme sürerken okuyanlar bloklanmaz
 * (MV'de benzersiz index gerekir: uq_mv_sube_aylik_gelir). PostgreSQL 17'de
 * bunun için MAINTAIN yetkisi gerekir; yalnızca rol_yonetici'de vardır.
 */
export async function raporuYenile(t: Islem): Promise<void> {
  await t.sorgu(`REFRESH MATERIALIZED VIEW CONCURRENTLY mv_sube_aylik_gelir`);
}
