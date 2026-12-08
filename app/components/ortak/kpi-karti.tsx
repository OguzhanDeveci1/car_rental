import Link from "next/link";
import type { LucideIcon } from "lucide-react";
import { ArrowUpRight, LockKeyhole } from "lucide-react";
import { cn } from "@/lib/utils";

type Vurgu = "notr" | "uyari" | "basari" | "hata" | "bilgi";

const VURGU: Record<Vurgu, string> = {
  notr: "bg-kiremit-pastel text-kiremit-en-koyu",
  uyari: "bg-uyari-zemin text-uyari-metin",
  basari: "bg-basari-zemin text-basari-metin",
  hata: "bg-hata-zemin text-hata",
  bilgi: "bg-bilgi-zemin text-bilgi-metin",
};

/**
 * Gösterge kartı: büyük rakam (sans, orantılı rakamlar), küçük taupe etiket,
 * isteğe bağlı açıklama ve bağlantı. Kaynak view kart altında yazılır.
 */
export function KpiKarti({
  etiket,
  deger,
  aciklama,
  ikon: Ikon,
  vurgu = "notr",
  href,
  kaynak,
}: {
  etiket: string;
  deger: string;
  aciklama?: string;
  ikon: LucideIcon;
  vurgu?: Vurgu;
  href?: string;
  kaynak: string;
}) {
  const icerik = (
    <>
      <div className="flex items-start justify-between gap-3">
        <p className="text-sm font-medium text-muted-foreground">{etiket}</p>
        <span aria-hidden="true" className={cn("grid size-9 shrink-0 place-items-center rounded-xl", VURGU[vurgu])}>
          <Ikon className="size-4.5" />
        </span>
      </div>
      <p className="mt-2 font-sans text-[2.1rem] leading-none font-semibold tracking-tight text-foreground tabular kirilabilir">{deger}</p>
      {aciklama && <p className="mt-2 text-sm text-muted-foreground">{aciklama}</p>}
      <p className="mt-3 flex items-center justify-between gap-2 border-t border-border pt-2.5 font-mono text-[0.68rem] text-muted-foreground">
        <span translate="no">{kaynak}</span>
        {href && <ArrowUpRight aria-hidden="true" className="size-3.5 text-taupe transition-transform group-hover:translate-x-0.5 group-hover:-translate-y-0.5" />}
      </p>
    </>
  );
  const sinif = "group block rounded-xl border border-border bg-card p-5 shadow-sicak";
  return href ? (
    <Link href={href} className={cn(sinif, "transition-[box-shadow,border-color] hover:border-kiremit-acik hover:shadow-sicak-lg")}>
      {icerik}
    </Link>
  ) : (
    <div className={sinif}>{icerik}</div>
  );
}

/** Rolün erişemediği bir kaynak için kart (veritabanı reddetti). */
export function KpiYetkisiz({ etiket, kaynak }: { etiket: string; kaynak: string }) {
  return (
    <div className="rounded-xl border border-dashed border-kum bg-card/60 p-5">
      <p className="text-sm font-medium text-muted-foreground">{etiket}</p>
      <p className="mt-3 flex items-center gap-2 text-sm">
        <LockKeyhole aria-hidden="true" className="size-4 text-taupe" />
        Rolünüzün bu veriye erişimi yok
      </p>
      <p className="mt-3 border-t border-border pt-2.5 font-mono text-[0.68rem] text-muted-foreground" translate="no">
        {kaynak}
      </p>
    </div>
  );
}
