import { z } from "zod";
import { bugunISO } from "@/lib/bicim";
import { SEGMENTLER, VITESLER, YAKIT_TIPLERI, type AracFiltresi } from "./araclar";

// URL'deki (searchParams) araç filtrelerini doğrular. Geçersiz bir değer
// yok sayılır; tarih aralığı hatalıysa açıklama döner.

const bos = z.literal("").transform(() => undefined);
const tamSayi = z.coerce.number().int().positive().optional().or(bos).catch(undefined);
const para = z.coerce.number().nonnegative().optional().or(bos).catch(undefined);
const tarih = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/)
  .optional()
  .or(bos)
  .catch(undefined);

const sema = z.object({
  sube: tamSayi,
  baslangic: tarih,
  bitis: tarih,
  segment: z.enum(SEGMENTLER).optional().or(bos).catch(undefined),
  yakit: z.enum(YAKIT_TIPLERI).optional().or(bos).catch(undefined),
  vites: z.enum(VITESLER).optional().or(bos).catch(undefined),
  min: para,
  max: para,
  gorunum: z.enum(["kart", "tablo"]).catch("kart"),
});

export interface CozulmusFiltre {
  filtre: AracFiltresi;
  gorunum: "kart" | "tablo";
  ham: Record<string, string>;
  tarihHatasi?: string;
}

export function aracFiltresiniCoz(params: Record<string, string | string[] | undefined>): CozulmusFiltre {
  const ham: Record<string, string> = {};
  for (const [k, v] of Object.entries(params)) if (typeof v === "string") ham[k] = v;
  const v = sema.parse(ham);

  let { baslangic, bitis } = v;
  let tarihHatasi: string | undefined;
  if (baslangic || bitis) {
    if (!baslangic || !bitis) tarihHatasi = "Fiyat ve müsaitlik için başlangıç ve bitiş tarihinin ikisini de seçin.";
    else if (baslangic < bugunISO()) tarihHatasi = "Başlangıç tarihi geçmişte olamaz.";
    else if (bitis <= baslangic) tarihHatasi = "Bitiş tarihi başlangıçtan sonra olmalı.";
    else if ((Date.parse(bitis) - Date.parse(baslangic)) / 86_400_000 > 90) tarihHatasi = "Kiralama en fazla 90 gün sürebilir (Kural 4).";
    if (tarihHatasi) baslangic = bitis = undefined;
  }

  return {
    filtre: {
      subeId: v.sube,
      baslangic,
      bitis,
      segment: v.segment,
      yakit: v.yakit,
      vites: v.vites,
      enAzUcret: v.min,
      enCokUcret: v.max,
    },
    gorunum: v.gorunum,
    ham,
    tarihHatasi,
  };
}
