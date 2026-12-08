import Link from "next/link";
import { CalendarX2, Fuel, Gauge, MapPin, Settings2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Plaka } from "@/components/ortak/plaka";
import { SegmentRozeti } from "@/components/ortak/segment-rozeti";
import { para, sayi } from "@/lib/bicim";
import type { MusaitArac } from "@/lib/sorgular/araclar";
import { FiyatOnizleme } from "./fiyat";

const YAKIT: Record<string, string> = { benzin: "Benzin", dizel: "Dizel", hibrit: "Hibrit", elektrik: "Elektrik" };
const VITES: Record<string, string> = { manuel: "Manuel", otomatik: "Otomatik" };

export function aracKiralaLinki(a: MusaitArac, baslangic?: string, bitis?: string) {
  const p = new URLSearchParams({ arac: String(a.arac_id) });
  if (baslangic && bitis) {
    p.set("baslangic", baslangic);
    p.set("bitis", bitis);
  }
  return `/kiralama/yeni?${p}`;
}

export function AracKarti({ arac: a, baslangic, bitis, gun }: { arac: MusaitArac; baslangic?: string; bitis?: string; gun?: number }) {
  const dolu = a.tarihte_musait === false;
  const baslikId = `arac-${a.arac_id}`;
  return (
    <article
      aria-labelledby={baslikId}
      className={`flex h-full flex-col rounded-xl border bg-card p-4 shadow-sicak transition-[box-shadow,border-color] hover:shadow-sicak-lg ${dolu ? "border-dashed border-kum opacity-80" : "border-border hover:border-kiremit-acik"}`}
    >
      <div className="flex items-start justify-between gap-2">
        <Plaka plaka={a.plaka} />
        <SegmentRozeti segment={a.segment} />
      </div>
      <h3 id={baslikId} className="mt-3 truncate font-heading text-lg font-semibold" title={`${a.marka} ${a.model}`}>
        {a.marka} {a.model}
      </h3>
      <p className="flex items-center gap-1 text-xs text-muted-foreground">
        <MapPin aria-hidden="true" className="size-3.5 text-taupe" />
        <span className="truncate">{a.sube_adi}</span>
      </p>
      <ul className="mt-3 grid grid-cols-2 gap-x-3 gap-y-1.5 text-xs text-muted-foreground">
        <li className="flex items-center gap-1.5">
          <Fuel aria-hidden="true" className="size-3.5 text-taupe" />
          {YAKIT[a.yakit_tipi] ?? a.yakit_tipi}
        </li>
        <li className="flex items-center gap-1.5">
          <Settings2 aria-hidden="true" className="size-3.5 text-taupe" />
          {VITES[a.vites] ?? a.vites}
        </li>
        <li className="flex items-center gap-1.5 tabular">
          <Gauge aria-hidden="true" className="size-3.5 text-taupe" />
          {sayi(a.km)} km
        </li>
        <li className="tabular">{a.model_yili} model</li>
      </ul>
      <div className="mt-4 flex flex-1 items-end justify-between gap-3 border-t border-border pt-3">
        {a.toplam_ucret != null && gun ? (
          dolu ? (
            <p className="flex items-center gap-1.5 text-sm font-medium text-hata">
              <CalendarX2 aria-hidden="true" className="size-4" />
              Seçilen tarihlerde dolu
            </p>
          ) : (
            <FiyatOnizleme toplam={a.toplam_ucret} gunlukUcret={a.gunluk_ucret} gun={gun} indirimOrani={a.indirim_orani ?? 0} />
          )
        ) : (
          <p>
            <span className="text-lg font-semibold tabular">{para(a.gunluk_ucret)}</span>
            <span className="text-xs text-muted-foreground"> / gün</span>
          </p>
        )}
        {dolu ? (
          <Button variant="outline" size="sm" disabled aria-label={`${a.plaka} seçilen tarihlerde dolu`}>
            Kiralanamaz
          </Button>
        ) : (
          <Button asChild size="sm">
            <Link href={aracKiralaLinki(a, baslangic, bitis)} aria-label={`${a.plaka} plakalı ${a.marka} ${a.model} aracını kirala`}>
              Kirala
            </Link>
          </Button>
        )}
      </div>
    </article>
  );
}
