import { CarFront, Gem, Leaf, Mountain } from "lucide-react";
import { cn } from "@/lib/utils";

// Segmente göre renk kodlu rozet. Renk tek başına anlam taşımaz: her
// rozette ikon ve yazı da vardır. (Kontrast: hepsi ≥ 7:1.)
const SEGMENT = {
  ekonomi: { etiket: "Ekonomi", sinif: "bg-[#efe5d8] text-foreground", ikon: Leaf },
  orta: { etiket: "Orta", sinif: "bg-kiremit-pastel text-kiremit-en-koyu", ikon: CarFront },
  premium: { etiket: "Premium", sinif: "bg-kiremit-en-koyu text-bej", ikon: Gem },
  suv: { etiket: "SUV", sinif: "bg-[#e1e4cc] text-[#3d4520]", ikon: Mountain },
} as const;

export type Segment = keyof typeof SEGMENT;

export function segmentEtiketi(s: string): string {
  return SEGMENT[s as Segment]?.etiket ?? s;
}

export function SegmentRozeti({ segment, className }: { segment: string; className?: string }) {
  const t = SEGMENT[segment as Segment] ?? SEGMENT.ekonomi;
  const Ikon = t.ikon;
  return (
    <span className={cn("inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-xs font-semibold", t.sinif, className)}>
      <Ikon aria-hidden="true" className="size-3.5" />
      {t.etiket}
    </span>
  );
}
