import type { Islem } from "@/lib/db";

// Takip sayfaları: geciken iadeler ve bakım. Her iki view de
// security_invoker = true: satırlar RLS ile kullanıcının şubesine süzülür.

export interface GecikenIade {
  kiralama_id: number;
  musteri_ad_soyad: string;
  musteri_telefon_maskeli: string;
  plaka: string;
  marka_model: string;
  sube_id: number;
  sube_adi: string;
  baslangic: string;
  bitis: string;
  gecikme_gun: number;
  gunluk_ucret: number;
  tahmini_ceza: number;
}

/** v_geciken_iadeler: en uzun gecikenden başlayarak */
export function gecikenIadeler(t: Islem) {
  return t.sorgu<GecikenIade>(`
    SELECT kiralama_id, musteri_ad_soyad, musteri_telefon_maskeli, plaka, marka_model,
           sube_id, sube_adi, baslangic, bitis, gecikme_gun, gunluk_ucret, tahmini_ceza
    FROM v_geciken_iadeler
    ORDER BY gecikme_gun DESC, tahmini_ceza DESC
  `);
}

export interface BakimAraci {
  arac_id: number;
  plaka: string;
  marka_model: string;
  durum: string;
  sube_adi: string;
  km: number;
  son_bakim_km: number | null;
  son_bakim_tarihi: string | null;
  son_bakimdan_beri_km: number;
  bakima_kalan_km: number;
  bakim_durumu: "gecikmiş" | "yaklaşıyor";
}

/** v_bakimi_yaklasan_araclar: bakımı gecikmiş olanlar önce (Kural 9) */
export function bakimiYaklasanlar(t: Islem) {
  return t.sorgu<BakimAraci>(`
    SELECT arac_id, plaka, marka_model, durum, sube_adi, km, son_bakim_km, son_bakim_tarihi,
           son_bakimdan_beri_km, bakima_kalan_km, bakim_durumu
    FROM v_bakimi_yaklasan_araclar
    ORDER BY bakima_kalan_km, plaka
  `);
}
