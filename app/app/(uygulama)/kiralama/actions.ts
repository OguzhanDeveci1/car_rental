"use server";

import { revalidatePath } from "next/cache";
import { gecersizGirdi, rolIleEylem } from "@/lib/eylem";
import type { EylemSonucu } from "@/lib/hatalar";
import { iadeSemasi, iptalSemasi, kiralamaSemasi, tarihAraligiSemasi } from "@/lib/semalar";
import { aracOnizleme, type AracOnizleme } from "@/lib/sorgular/araclar";
import { aracIade, iadeOnizleme, kiralamaIptal, kiralamaOlustur, type IadeOnizleme } from "@/lib/sorgular/kiralama";
import { maskeliMusteriAra, type MaskeliMusteri } from "@/lib/sorgular/musteriler";

// Kiralama sihirbazı ve aktif kiralamalar sayfasının sunucu eylemleri.
// Her eylem girdiyi zod ile yeniden doğrular ve kullanıcının rolüyle çalışır.

/** Sihirbaz 1. adım: fn_arac_musait_mi + fn_kiralama_ucreti */
export async function aracOnizle(aracId: number, baslangic: string, bitis: string): Promise<EylemSonucu<AracOnizleme | null>> {
  const tarih = tarihAraligiSemasi.safeParse({ baslangic, bitis });
  if (!tarih.success) return gecersizGirdi(tarih.error.issues[0].message);
  if (!Number.isInteger(aracId) || aracId <= 0) return gecersizGirdi("Araç seçin.");
  return rolIleEylem((t) => aracOnizleme(t, aracId, baslangic, bitis));
}

/** Sihirbaz 2. adım: v_musteri_maskeli üzerinden arama */
export async function musteriAra(arama: string): Promise<EylemSonucu<MaskeliMusteri[]>> {
  const metin = String(arama ?? "").slice(0, 60);
  return rolIleEylem((t) => maskeliMusteriAra(t, metin, 25));
}

/** Sihirbaz onayı: CALL sp_kiralama_olustur */
export async function kiralamaOlusturEylemi(girdi: unknown): Promise<EylemSonucu<number>> {
  const v = kiralamaSemasi.safeParse(girdi);
  if (!v.success) return gecersizGirdi(v.error.issues[0].message);
  const sonuc = await rolIleEylem(async (t, oturum) => {
    // personel_id kullanıcıdan alınmaz: oturumdaki demo kullanıcının
    // personel kaydı (personel.db_kullanici eşleşmesi). Procedure bunu
    // SET ROLE ile seçilen kullanıcıya karşı ayrıca doğrular.
    if (!oturum.personel) throw Object.assign(new Error("Oturumdaki kullanıcının personel kaydı bulunamadı."), { code: "P0002" });
    return kiralamaOlustur(t, { ...v.data, personelId: oturum.personel.personel_id });
  });
  if (sonuc.ok) {
    revalidatePath("/kiralamalar");
    revalidatePath("/panel");
    revalidatePath("/araclar");
  }
  return sonuc;
}

/** İade modalı: önizleme (km sınırları ve fn_gecikme_cezasi) */
export async function iadeOnizle(kiralamaId: number): Promise<EylemSonucu<IadeOnizleme | null>> {
  if (!Number.isInteger(kiralamaId) || kiralamaId <= 0) return gecersizGirdi("Geçersiz kiralama.");
  return rolIleEylem((t) => iadeOnizleme(t, kiralamaId));
}

/** CALL sp_arac_iade */
export async function aracIadeEylemi(girdi: unknown): Promise<EylemSonucu<undefined>> {
  const v = iadeSemasi.safeParse(girdi);
  if (!v.success) return gecersizGirdi(v.error.issues[0].message);
  const sonuc = await rolIleEylem(async (t) => {
    await aracIade(t, {
      kiralamaId: v.data.kiralamaId,
      iadeKm: v.data.iadeKm,
      odemeYontemi: v.data.odemeYontemi,
      kartSon4: v.data.odemeYontemi === "kredi_karti" ? (v.data.kartSon4 ?? null) : null,
    });
    return undefined;
  });
  if (sonuc.ok) {
    revalidatePath("/kiralamalar");
    revalidatePath("/panel");
    revalidatePath("/geciken-iadeler");
    revalidatePath("/bakim");
  }
  return sonuc;
}

/** CALL sp_kiralama_iptal */
export async function kiralamaIptalEylemi(girdi: unknown): Promise<EylemSonucu<undefined>> {
  const v = iptalSemasi.safeParse(girdi);
  if (!v.success) return gecersizGirdi(v.error.issues[0].message);
  const sonuc = await rolIleEylem(async (t) => {
    await kiralamaIptal(t, v.data);
    return undefined;
  });
  if (sonuc.ok) {
    revalidatePath("/kiralamalar");
    revalidatePath("/panel");
  }
  return sonuc;
}
