// Demo kullanıcıların BEYAZ LİSTESİ.
//
// SET LOCAL ROLE komutuna yalnızca bu listedeki adlar girebilir. Liste
// sabittir; kullanıcıdan gelen hiçbir değer doğrudan SQL'e eklenmez
// (bkz. lib/db.ts → withRole). Bu dosya tarayıcıya da gönderilebilir:
// içinde gizli bilgi yoktur, yalnızca görünüm metinleri vardır.
//
// Ad, soyad ve şube bilgisi veritabanından (personel.db_kullanici
// eşleşmesi) okunur; burada yalnızca rol ve yetki özeti tutulur.

// Adlar sql/03'teki personel.db_kullanici değerleriyle aynı olmalıdır;
// veritabanı rolleri sql/08'de o kolondan oluşturulur.

const YONETICILER = ["yonetici1", "yonetici_ank", "yonetici_izm", "yonetici_ant", "yonetici_bur", "yonetici_tra"] as const;
const MUHASEBECILER = ["muhasebe1"] as const;
const SUBE_PERSONELI = [
  "personel_ist", "personel_ist2", "personel_ist3", "personel_ist4",
  "personel_ank", "personel_ank2", "personel_ank3", "personel_ank4",
  "personel_izm", "personel_izm2", "personel_izm3", "personel_izm4", "personel_izm5",
  "personel_ant", "personel_ant2", "personel_ant3",
  "personel_bur", "personel_bur2", "personel_bur3",
  "personel_tra", "personel_tra2", "personel_tra3",
] as const;

export const DEMO_KULLANICILAR = [...YONETICILER, ...MUHASEBECILER, ...SUBE_PERSONELI] as const;

export type DemoKullanici = (typeof DEMO_KULLANICILAR)[number];

/** Veritabanındaki grup rolüne karşılık gelen uygulama rolü. */
export type UygulamaRolu = "yonetici" | "sube_personeli" | "muhasebe";

export interface RolTanimi {
  rol: UygulamaRolu;
  /** Veritabanı grup rolü (sql/08) */
  dbRolu: "rol_yonetici" | "rol_sube_personeli" | "rol_muhasebe";
  rolEtiketi: string;
  /** Giriş sayfasında gösterilen yetki özeti */
  yetkiOzeti: string[];
}

export interface KullaniciTanimi extends RolTanimi {
  kullanici: DemoKullanici;
}

export const ROL_TANIMLARI: Record<UygulamaRolu, RolTanimi> = {
  yonetici: {
    rol: "yonetici",
    dbRolu: "rol_yonetici",
    rolEtiketi: "Yönetici",
    yetkiOzeti: [
      "Tüm şubelerin verisini görür",
      "Müşteri kimlik bilgilerini maskesiz görür",
      "Raporları yeniler (REFRESH MATERIALIZED VIEW)",
    ],
  },
  sube_personeli: {
    rol: "sube_personeli",
    dbRolu: "rol_sube_personeli",
    rolEtiketi: "Şube personeli",
    yetkiOzeti: [
      "Yalnızca kendi şubesinin araç ve kiralamalarını görür (RLS)",
      "Müşteri kimlik bilgilerini maskeli görür",
      "Kiralama, iade ve iptal işlemlerini procedure ile yapar",
    ],
  },
  muhasebe: {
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

function tanimla(kullanicilar: readonly DemoKullanici[], rol: UygulamaRolu): [DemoKullanici, KullaniciTanimi][] {
  return kullanicilar.map((kullanici) => [kullanici, { ...ROL_TANIMLARI[rol], kullanici }]);
}

export const KULLANICI_TANIMLARI = Object.fromEntries([
  ...tanimla(YONETICILER, "yonetici"),
  ...tanimla(MUHASEBECILER, "muhasebe"),
  ...tanimla(SUBE_PERSONELI, "sube_personeli"),
]) as Record<DemoKullanici, KullaniciTanimi>;

export function demoKullaniciMi(deger: unknown): deger is DemoKullanici {
  return typeof deger === "string" && (DEMO_KULLANICILAR as readonly string[]).includes(deger);
}
