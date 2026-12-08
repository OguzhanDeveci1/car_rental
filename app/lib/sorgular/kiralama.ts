import "server-only";

import type { Islem } from "@/lib/db";

export interface AktifKiralama {
  kiralama_id: number;
  musteri_id: number;
  musteri_ad_soyad: string;
  musteri_telefon_maskeli: string;
  arac_id: number;
  plaka: string;
  marka_model: string;
  sube_id: number;
  sube_adi: string;
  personel_ad_soyad: string;
  baslangic: string;
  bitis: string;
  kalan_gun: number;
  gecikmis: boolean;
  gunluk_ucret: number;
  toplam_ucret: number;
}

/** v_aktif_kiralamalar (security_invoker + RLS: personel yalnızca kendi şubesi) */
export function aktifKiralamalar(t: Islem) {
  return t.sorgu<AktifKiralama>(`
    SELECT kiralama_id, musteri_id, musteri_ad_soyad, musteri_telefon_maskeli, arac_id, plaka,
           marka_model, sube_id, sube_adi, personel_ad_soyad, baslangic, bitis, kalan_gun,
           gecikmis, gunluk_ucret, toplam_ucret
    FROM v_aktif_kiralamalar
    ORDER BY kalan_gun, kiralama_id
  `);
}

export interface IadeOnizleme {
  kiralama_id: number;
  plaka: string;
  baslangic: string;
  bitis: string;
  baslangic_km: number;
  arac_km: number;
  toplam_ucret: number;
  gunluk_ucret: number;
  gecikme_gun: number;
  /** fn_gecikme_cezasi(kiralama, bugün); kiralama henüz başlamadıysa null */
  ceza: number | null;
  basladi: boolean;
}

/**
 * İade modalı için önizleme. kiralama ve arac tabloları RLS'lidir: başka
 * şubenin kiralaması satır döndürmez. Ceza fn_gecikme_cezasi ile (Kural 6).
 */
export function iadeOnizleme(t: Islem, kiralamaId: number) {
  return t.tekSatir<IadeOnizleme>(
    `
    SELECT k.kiralama_id, a.plaka, k.baslangic, k.bitis, k.baslangic_km, a.km AS arac_km,
           k.toplam_ucret, k.gunluk_ucret,
           GREATEST(current_date - k.bitis, 0)                     AS gecikme_gun,
           CASE WHEN k.baslangic <= current_date
                THEN fn_gecikme_cezasi(k.kiralama_id, current_date) END AS ceza,
           (k.baslangic <= current_date)                           AS basladi
    FROM kiralama k
    JOIN arac a ON a.arac_id = k.arac_id
    WHERE k.kiralama_id = $1 AND k.durum = 'aktif'
    `,
    [kiralamaId],
  );
}

/** CALL sp_kiralama_olustur — personel_id oturumdaki kullanıcının kaydından gelir. */
export async function kiralamaOlustur(
  t: Islem,
  p: { aracId: number; musteriId: number; personelId: number; baslangic: string; bitis: string },
): Promise<number> {
  const s = await t.tekSatir<{ p_kiralama_id: number }>(
    `CALL sp_kiralama_olustur($1, $2, $3, $4::date, $5::date, NULL)`,
    [p.aracId, p.musteriId, p.personelId, p.baslangic, p.bitis],
  );
  if (!s) throw new Error("Procedure kiralama numarası döndürmedi.");
  return s.p_kiralama_id;
}

/** CALL sp_arac_iade — Kural 6 (ceza), 8 (km), 9 (bakım eşiği) procedure içinde. */
export async function aracIade(
  t: Islem,
  p: { kiralamaId: number; iadeKm: number; odemeYontemi: string; kartSon4: string | null },
) {
  await t.sorgu(`CALL sp_arac_iade($1, $2, $3, $4)`, [p.kiralamaId, p.iadeKm, p.odemeYontemi, p.kartSon4]);
}

/** CALL sp_kiralama_iptal — yalnızca başlamamış aktif kiralamalar. */
export async function kiralamaIptal(t: Islem, p: { kiralamaId: number; neden: string }) {
  await t.sorgu(`CALL sp_kiralama_iptal($1, $2)`, [p.kiralamaId, p.neden]);
}
