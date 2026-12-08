// Yerelleştirilmiş biçimlendiriciler (tr-TR). Tarayıcıda da kullanılabilir.

import { differenceInCalendarDays, format, formatDistanceStrict, parseISO } from "date-fns";
import { tr } from "date-fns/locale";

const paraBicimi = new Intl.NumberFormat("tr-TR", { style: "currency", currency: "TRY" });
const kisaParaBicimi = new Intl.NumberFormat("tr-TR", {
  style: "currency",
  currency: "TRY",
  notation: "compact",
  maximumFractionDigits: 1,
});
const sayiBicimi = new Intl.NumberFormat("tr-TR");

/** ₺1.250,00 */
export function para(deger: number | null | undefined): string {
  return deger == null ? "—" : paraBicimi.format(deger);
}

/** ₺1,2 Mn (grafik eksenleri ve KPI'lar için) */
export function kisaPara(deger: number): string {
  return kisaParaBicimi.format(deger);
}

/** 12.345 */
export function sayi(deger: number | null | undefined): string {
  return deger == null ? "—" : sayiBicimi.format(deger);
}

/** Veritabanından 'YYYY-MM-DD' metni olarak gelen DATE değerini yerel gün olarak okur. */
export function gunOku(deger: string | Date): Date {
  return typeof deger === "string" ? parseISO(deger) : deger;
}

/** 08.12.2026 */
export function tarih(deger: string | Date | null | undefined): string {
  return deger == null ? "—" : format(gunOku(deger), "dd.MM.yyyy");
}

/** 08.12.2026 14:05 */
export function tarihSaat(deger: string | Date | null | undefined): string {
  return deger == null ? "—" : format(typeof deger === "string" ? new Date(deger) : deger, "dd.MM.yyyy HH:mm");
}

/** Aralık 2026 */
export function ayAdi(deger: string | Date): string {
  return format(gunOku(deger), "LLLL yyyy", { locale: tr });
}

/** Ara 26 (grafik ekseni) */
export function kisaAy(deger: string | Date): string {
  return format(gunOku(deger), "LLL yy", { locale: tr });
}

/** "3 gün gecikmiş", "2 gün kaldı", "bugün" */
export function gunFarkiMetni(gun: number, bicim: "kalan" | "gecikme" = "kalan"): string {
  if (gun === 0) return bicim === "kalan" ? "bugün bitiyor" : "bugün";
  if (bicim === "gecikme" || gun < 0) return `${Math.abs(gun)} gün gecikmiş`;
  return `${gun} gün kaldı`;
}

/** İki DATE arasındaki gün sayısı (bitiş − başlangıç), kiralama süresi gibi. */
export function gunSayisi(baslangic: string | Date, bitis: string | Date): number {
  return differenceInCalendarDays(gunOku(bitis), gunOku(baslangic));
}

/** "5 dakika önce" */
export function goreli(deger: Date, simdi = new Date()): string {
  return formatDistanceStrict(deger, simdi, { locale: tr, addSuffix: true });
}

/** Bugünün tarihi 'YYYY-MM-DD' (Türkiye saatiyle; veritabanı da Europe/Istanbul). */
export function bugunISO(): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Istanbul" }).format(new Date());
}

/** 'YYYY-MM-DD' + n gün */
export function gunEkle(iso: string, n: number): string {
  const d = parseISO(iso);
  d.setDate(d.getDate() + n);
  return format(d, "yyyy-MM-dd");
}
