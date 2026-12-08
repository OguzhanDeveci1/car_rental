// Gelir grafiklerinin ortak yardımcıları (istemci ve sunucuda kullanılabilir).

export interface GelirNoktasi {
  sube_id: number;
  sube_adi: string;
  ay: string;
  kiralama_sayisi: number;
  toplam_gelir: number;
}

export interface SubeSerisi {
  id: number;
  ad: string;
  /** Kısa ad (lejant/eksen için): "İstanbul Kadıköy Şubesi" → "İstanbul Kadıköy" */
  kisaAd: string;
  renk: string;
}

/** Renk şubeye bağlıdır (sube_id sırası), sıralamaya göre değişmez. */
export function subeRengi(subeId: number): string {
  return `var(--chart-${((subeId - 1) % 6) + 1})`;
}

export function seriler(veri: GelirNoktasi[]): SubeSerisi[] {
  const m = new Map<number, string>();
  for (const v of veri) m.set(v.sube_id, v.sube_adi);
  return [...m.entries()]
    .sort((a, b) => a[0] - b[0])
    .map(([id, ad]) => ({ id, ad, kisaAd: ad.replace(/\s*Şubesi$/, ""), renk: subeRengi(id) }));
}

/** Şube × ay satırlarını grafik için ay başına tek satıra çevirir: { ay, s1, s2, ... } */
export function ayaGorePivot(veri: GelirNoktasi[]): Array<Record<string, number | string>> {
  const aylar = new Map<string, Record<string, number | string>>();
  for (const v of veri) {
    const satir = aylar.get(v.ay) ?? { ay: v.ay };
    satir[`s${v.sube_id}`] = v.toplam_gelir;
    aylar.set(v.ay, satir);
  }
  return [...aylar.values()].sort((a, b) => String(a.ay).localeCompare(String(b.ay)));
}
