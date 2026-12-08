import "server-only";

import { withRole, type Islem } from "@/lib/db";
import { hatayiCevir, type KullaniciHatasi } from "@/lib/hatalar";
import type { DemoKullanici } from "@/lib/auth/kullanicilar";

/** Sayfa verisinin sonucu: veri, yetki reddi ya da başka bir hata. */
export type Okuma<T> =
  | { durum: "tamam"; veri: T }
  | { durum: "yetkisiz"; hata: KullaniciHatasi }
  | { durum: "hata"; hata: KullaniciHatasi };

/**
 * Sorguları kullanıcının rolüyle çalıştırır ve hatayı yakalar.
 * "permission denied" (42501) ayrı bir durum olarak döner; sayfa bunu
 * "erişim yetkiniz yok" ekranına çevirir.
 */
export async function rolIleOku<T>(kullanici: DemoKullanici, is: (t: Islem) => Promise<T>): Promise<Okuma<T>> {
  try {
    return { durum: "tamam", veri: await withRole(kullanici, is) };
  } catch (e) {
    const hata = hatayiCevir(e);
    // Yetki reddi ve iş kuralı hataları beklenen durumlardır; yalnızca
    // bağlantı ve bilinmeyen hatalar sunucu günlüğüne yazılır.
    if (hata.tur === "baglanti" || hata.tur === "bilinmeyen") console.error("[veritabanı]", e);
    return hata.tur === "yetki" && hata.kod === "42501" ? { durum: "yetkisiz", hata } : { durum: "hata", hata };
  }
}
