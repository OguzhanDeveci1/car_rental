// Demo kullanıcıların BEYAZ LİSTESİ.
//
// SET LOCAL ROLE komutuna yalnızca bu listedeki adlar girebilir. Liste
// sabittir; kullanıcıdan gelen hiçbir değer doğrudan SQL'e eklenmez
// (bkz. lib/db.ts → withRole). Bu dosya tarayıcıya da gönderilebilir:
// içinde gizli bilgi yoktur, yalnızca görünüm metinleri vardır.
//
// Ad, soyad ve şube bilgisi veritabanından (personel.db_kullanici
// eşleşmesi) okunur; burada yalnızca rol ve yetki özeti tutulur.

export const DEMO_KULLANICILAR = ["yonetici1", "personel_ist", "personel_ank", "muhasebe1"] as const;

export type DemoKullanici = (typeof DEMO_KULLANICILAR)[number];

/** Veritabanındaki grup rolüne karşılık gelen uygulama rolü. */
export type UygulamaRolu = "yonetici" | "sube_personeli" | "muhasebe";

export interface KullaniciTanimi {
  kullanici: DemoKullanici;
  rol: UygulamaRolu;
  /** Veritabanı grup rolü (sql/08) */
  dbRolu: "rol_yonetici" | "rol_sube_personeli" | "rol_muhasebe";
  rolEtiketi: string;
  /** Giriş kartında gösterilen yetki özeti */
  yetkiOzeti: string[];
}

export const KULLANICI_TANIMLARI: Record<DemoKullanici, KullaniciTanimi> = {
  yonetici1: {
    kullanici: "yonetici1",
    rol: "yonetici",
    dbRolu: "rol_yonetici",
    rolEtiketi: "Yönetici",
    yetkiOzeti: [
      "Tüm şubelerin verisini görür",
      "Müşteri kimlik bilgilerini maskesiz görür",
      "Raporları yeniler (REFRESH MATERIALIZED VIEW)",
    ],
  },
  personel_ist: {
    kullanici: "personel_ist",
    rol: "sube_personeli",
    dbRolu: "rol_sube_personeli",
    rolEtiketi: "Şube personeli",
    yetkiOzeti: [
      "Yalnızca İstanbul şubesinin araç ve kiralamalarını görür (RLS)",
      "Müşteri kimlik bilgilerini maskeli görür",
      "Kiralama, iade ve iptal işlemlerini procedure ile yapar",
    ],
  },
  personel_ank: {
    kullanici: "personel_ank",
    rol: "sube_personeli",
    dbRolu: "rol_sube_personeli",
    rolEtiketi: "Şube personeli",
    yetkiOzeti: [
      "Yalnızca Ankara şubesinin araç ve kiralamalarını görür (RLS)",
      "Müşteri kimlik bilgilerini maskeli görür",
      "Kiralama, iade ve iptal işlemlerini procedure ile yapar",
    ],
  },
  muhasebe1: {
    kullanici: "muhasebe1",
    rol: "muhasebe",
    dbRolu: "rol_muhasebe",
    rolEtiketi: "Muhasebe",
    yetkiOzeti: [
      "Ödemeleri ve gelir raporlarını yalnızca okur",
      "Kiralamalarda yalnızca tutar ve tarih kolonlarını görür",
      "Müşteri bilgilerine erişemez",
    ],
  },
};

export function demoKullaniciMi(deger: unknown): deger is DemoKullanici {
  return typeof deger === "string" && (DEMO_KULLANICILAR as readonly string[]).includes(deger);
}
