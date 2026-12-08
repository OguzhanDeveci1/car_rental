import "server-only";

import { withRole, type Islem } from "@/lib/db";
import { hatayiCevir, type EylemSonucu } from "@/lib/hatalar";
import { oturumuZorunluKil, type Oturum } from "@/lib/auth/oturum";

/**
 * Sunucu eylemlerinin ortak gövdesi:
 *  1. Oturumu yeniden doğrular (eylemler proxy'ye güvenmez),
 *  2. işi kullanıcının rolüyle (withRole) çalıştırır,
 *  3. procedure NOTICE'larını ve hataları serileştirilebilir biçimde döndürür.
 */
export async function rolIleEylem<T>(is: (t: Islem, oturum: Oturum) => Promise<T>): Promise<EylemSonucu<T>> {
  const oturum = await oturumuZorunluKil();
  let bildirimler: string[] = [];
  try {
    const veri = await withRole(oturum.kullanici, async (t) => {
      const sonuc = await is(t, oturum);
      bildirimler = [...t.bildirimler];
      return sonuc;
    });
    return { ok: true, veri, bildirimler };
  } catch (e) {
    const hata = hatayiCevir(e);
    if (hata.tur === "baglanti" || hata.tur === "bilinmeyen") console.error("[eylem]", e);
    return { ok: false, hata };
  }
}

/** Doğrulama hatası (zod) için ortak sonuç. */
export function gecersizGirdi(mesaj: string): EylemSonucu<never> {
  return { ok: false, hata: { tur: "gecersiz", baslik: "Eksik ya da geçersiz bilgi", mesaj } };
}
