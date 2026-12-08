import "server-only";

import { uygulamaOlarak } from "@/lib/db";
import { DEMO_KULLANICILAR, type DemoKullanici } from "@/lib/auth/kullanicilar";

// Demo kullanıcıların personel kaydı: personel.db_kullanici eşleşmesi.
//
// app_kullanici'nin KENDİ yetkisiyle (SET ROLE olmadan) okunur; çünkü:
//   - giriş sayfası henüz kimse giriş yapmamışken gösterilir,
//   - şube personeli personel.db_kullanici kolonunu göremez (sql/08),
//   - muhasebe personel tablosuna hiç erişemez.
// sp_kiralama_olustur'a verilen personel_id buradan gelir; procedure bunu
// SET ROLE ile seçilen kullanıcıya karşı ayrıca doğrular.

export interface DemoPersonel {
  kullanici: DemoKullanici;
  personel_id: number;
  ad: string;
  soyad: string;
  sube_id: number;
  sube_adi: string;
}

const SQL_DEMO_PERSONEL = `
  SELECT p.db_kullanici AS kullanici, p.personel_id, p.ad, p.soyad, p.sube_id, s.ad AS sube_adi
  FROM personel p
  JOIN sube s ON s.sube_id = p.sube_id
  WHERE p.db_kullanici = ANY($1::text[])
`;

export async function demoPersonelleriGetir(): Promise<Map<DemoKullanici, DemoPersonel>> {
  const satirlar = await uygulamaOlarak((t) => t.sorgu<DemoPersonel>(SQL_DEMO_PERSONEL, [DEMO_KULLANICILAR]));
  return new Map(satirlar.map((s) => [s.kullanici, s]));
}

export async function demoPersoneliGetir(kullanici: DemoKullanici): Promise<DemoPersonel | null> {
  return uygulamaOlarak((t) => t.tekSatir<DemoPersonel>(SQL_DEMO_PERSONEL, [[kullanici]]));
}
