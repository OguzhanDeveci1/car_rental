// Oturum cookie'si: imzalı (HMAC-SHA256), httpOnly.
//
// Biçim: base64url(JSON {k: kullanıcı, iat: saniye}) + "." + base64url(imza)
// Cookie yalnızca hangi demo kullanıcının seçildiğini taşır; şifre ya da
// veritabanı bilgisi içermez. İmza, cookie'nin tarayıcıda değiştirilip
// başka bir kullanıcıya geçilmesini engeller.
//
// Bu modül hem proxy.ts'de hem de sunucu bileşenlerinde kullanılır
// (ikisi de Node.js çalışma ortamı).

import { createHmac, timingSafeEqual } from "node:crypto";
import { demoKullaniciMi, type DemoKullanici } from "./kullanicilar";

export const OTURUM_COOKIE = "arac_oturum";
/** Oturum süresi: 8 saat (bir iş günü) */
export const OTURUM_SURESI_SN = 8 * 60 * 60;

function gizliAnahtar(): string {
  const anahtar = process.env.SESSION_SECRET;
  if (!anahtar || anahtar.length < 32) {
    throw new Error(
      "SESSION_SECRET tanımlı değil ya da 32 karakterden kısa. Proje kökündeki .env dosyasına ekleyin (bkz. app/.env.example).",
    );
  }
  return anahtar;
}

function imzala(veri: string): string {
  return createHmac("sha256", gizliAnahtar()).update(veri).digest("base64url");
}

export function oturumDegeriOlustur(kullanici: DemoKullanici, simdi = Date.now()): string {
  const govde = Buffer.from(JSON.stringify({ k: kullanici, iat: Math.floor(simdi / 1000) })).toString("base64url");
  return `${govde}.${imzala(govde)}`;
}

/** İmza, süre ve beyaz liste kontrolünden geçerse kullanıcıyı döndürür. */
export function oturumDegeriniCoz(deger: string | undefined, simdi = Date.now()): DemoKullanici | null {
  if (!deger) return null;
  const nokta = deger.indexOf(".");
  if (nokta <= 0) return null;
  const govde = deger.slice(0, nokta);
  const gelenImza = Buffer.from(deger.slice(nokta + 1), "base64url");
  const beklenenImza = Buffer.from(imzala(govde), "base64url");
  if (gelenImza.length !== beklenenImza.length || !timingSafeEqual(gelenImza, beklenenImza)) {
    return null;
  }
  try {
    const { k, iat } = JSON.parse(Buffer.from(govde, "base64url").toString("utf8")) as { k?: unknown; iat?: unknown };
    if (typeof iat !== "number" || simdi / 1000 - iat > OTURUM_SURESI_SN) return null;
    return demoKullaniciMi(k) ? k : null;
  } catch {
    return null;
  }
}
