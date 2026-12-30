// Form doğrulama şemaları (zod). İstemcide anlık doğrulama, sunucu
// eyleminde ise aynı şema ile yeniden doğrulama yapılır: tarayıcıdan gelen
// veriye güvenilmez. İş kurallarının asıl denetimi veritabanındadır
// (procedure ve kısıtlar); buradaki kontroller kullanıcıya erken geri
// bildirim içindir.

import { z } from "zod";

const tarih = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Tarih seçin.");
const pozitifId = z.coerce.number().int().positive();

export const tarihAraligiSemasi = z
  .object({ baslangic: tarih, bitis: tarih })
  .refine((v) => v.bitis > v.baslangic, { message: "Bitiş tarihi başlangıçtan sonra olmalı.", path: ["bitis"] })
  .refine(
    (v) => (Date.parse(v.bitis) - Date.parse(v.baslangic)) / 86_400_000 <= 90,
    { message: "Kiralama en fazla 90 gün sürebilir (Kural 4).", path: ["bitis"] },
  );

export const kiralamaSemasi = z
  .object({
    aracId: pozitifId.describe("Araç"),
    musteriId: pozitifId,
    baslangic: tarih,
    bitis: tarih,
  })
  .refine((v) => v.bitis > v.baslangic, { message: "Bitiş tarihi başlangıçtan sonra olmalı.", path: ["bitis"] })
  .refine(
    (v) => (Date.parse(v.bitis) - Date.parse(v.baslangic)) / 86_400_000 <= 90,
    { message: "Kiralama en fazla 90 gün sürebilir (Kural 4).", path: ["bitis"] },
  );
export type KiralamaGirdisi = z.infer<typeof kiralamaSemasi>;

export const ODEME_YONTEMLERI = ["nakit", "kredi_karti", "havale"] as const;
export const ODEME_ETIKETLERI: Record<(typeof ODEME_YONTEMLERI)[number], string> = {
  nakit: "Nakit",
  kredi_karti: "Kredi kartı",
  havale: "Havale",
};

export const iadeSemasi = z
  .object({
    kiralamaId: pozitifId,
    iadeKm: z.coerce
      .number({ error: "Kilometre girin." })
      .int("Kilometre tam sayı olmalı.")
      .nonnegative("Kilometre negatif olamaz."),
    odemeYontemi: z.enum(ODEME_YONTEMLERI, { error: "Ödeme yöntemi seçin." }),
    kartSon4: z.string().trim().optional(),
  })
  .refine((v) => v.odemeYontemi !== "kredi_karti" || /^\d{4}$/.test(v.kartSon4 ?? ""), {
    message: "Kartın son 4 hanesini girin (örn. 1234).",
    path: ["kartSon4"],
  });
export type IadeGirdisi = z.infer<typeof iadeSemasi>;

export const iptalSemasi = z.object({
  kiralamaId: pozitifId,
  neden: z.string().trim().min(3, "İptal nedenini en az 3 karakterle yazın.").max(255, "En fazla 255 karakter."),
});
export type IptalGirdisi = z.infer<typeof iptalSemasi>;

/** Tekrar (TC, e-posta, ehliyet no) ve 18 yaş/ehliyet denetimi sp_musteri_ekle'dedir. */
export const musteriSemasi = z.object({
  tcNo: z.string().trim().regex(/^[1-9]\d{10}$/, "TC kimlik no 11 haneli olmalı ve 0 ile başlamamalı."),
  ad: z.string().trim().min(1, "Ad girin.").max(50, "En fazla 50 karakter."),
  soyad: z.string().trim().min(1, "Soyad girin.").max(50, "En fazla 50 karakter."),
  dogumTarihi: tarih,
  telefon: z
    .string()
    .trim()
    .refine((v) => /^(90|0)?[1-9]\d{9}$/.test(v.replace(/\D/g, "")), "Telefonu alan koduyla girin (örn. 0532 123 45 67)."),
  email: z.union([z.literal(""), z.email("E-posta adresi geçersiz.").max(150, "En fazla 150 karakter.")]),
  ehliyetNo: z.string().trim().min(1, "Ehliyet no girin.").max(20, "En fazla 20 karakter."),
  ehliyetTarihi: tarih,
});
export type MusteriGirdisi = z.infer<typeof musteriSemasi>;
