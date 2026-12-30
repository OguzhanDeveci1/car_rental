"use server";

import { revalidatePath } from "next/cache";
import { gecersizGirdi, rolIleEylem } from "@/lib/eylem";
import type { EylemSonucu } from "@/lib/hatalar";
import { musteriSemasi } from "@/lib/semalar";
import { maskeliMusteri, musteriEkle, type MaskeliMusteri } from "@/lib/sorgular/musteriler";

/** "Yeni müşteri" formu: CALL sp_musteri_ekle. Oluşan kayıt maskeli view'dan okunup döner. */
export async function musteriEkleEylemi(girdi: unknown): Promise<EylemSonucu<MaskeliMusteri>> {
  const v = musteriSemasi.safeParse(girdi);
  if (!v.success) return gecersizGirdi(v.error.issues[0].message);
  const sonuc = await rolIleEylem(async (t) => {
    const id = await musteriEkle(t, v.data);
    const musteri = await maskeliMusteri(t, id);
    if (!musteri) throw new Error("Eklenen müşteri okunamadı.");
    return musteri;
  });
  if (sonuc.ok) revalidatePath("/musteriler");
  return sonuc;
}
