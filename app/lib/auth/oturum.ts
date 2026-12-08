import "server-only";

import { cache } from "react";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { OTURUM_COOKIE, oturumDegeriniCoz } from "./imza";
import { KULLANICI_TANIMLARI, type DemoKullanici, type KullaniciTanimi } from "./kullanicilar";
import { demoPersoneliGetir, type DemoPersonel } from "@/lib/sorgular/personel";

export interface Oturum extends KullaniciTanimi {
  kullanici: DemoKullanici;
  /** Veritabanındaki personel kaydı (bulunamazsa null) */
  personel: DemoPersonel | null;
}

/** Cookie'deki imzalı oturumu okur; geçersizse null. */
export const oturumKullanicisi = cache(async (): Promise<DemoKullanici | null> => {
  const deger = (await cookies()).get(OTURUM_COOKIE)?.value;
  return oturumDegeriniCoz(deger);
});

/**
 * Sayfa ve sunucu eylemlerinin başında çağrılır. Oturum yoksa /giris'e
 * yönlendirir. (proxy.ts de yönlendirir; ama sunucu eylemleri her zaman
 * kendi kontrolünü yapmalıdır.)
 */
export const oturumuZorunluKil = cache(async (): Promise<Oturum> => {
  const kullanici = await oturumKullanicisi();
  if (!kullanici) redirect("/giris");
  const personel = await demoPersoneliGetir(kullanici);
  return { ...KULLANICI_TANIMLARI[kullanici], kullanici, personel };
});
