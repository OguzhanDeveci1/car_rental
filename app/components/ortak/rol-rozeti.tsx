import { Calculator, ShieldUser, Store } from "lucide-react";
import { cn } from "@/lib/utils";
import type { UygulamaRolu } from "@/lib/auth/kullanicilar";

const ROL_STILI: Record<UygulamaRolu, { etiket: string; sinif: string; ikon: typeof Store }> = {
  yonetici: { etiket: "Yönetici", sinif: "bg-kiremit text-bej-acik", ikon: ShieldUser },
  sube_personeli: { etiket: "Şube personeli", sinif: "bg-kiremit-pastel text-kiremit-en-koyu", ikon: Store },
  muhasebe: { etiket: "Muhasebe", sinif: "bg-bilgi-zemin text-bilgi-metin", ikon: Calculator },
};

export function RolRozeti({ rol, className }: { rol: UygulamaRolu; className?: string }) {
  const { etiket, sinif, ikon: Ikon } = ROL_STILI[rol];
  return (
    <span className={cn("inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-semibold", sinif, className)}>
      <Ikon aria-hidden="true" className="size-3.5" />
      {etiket}
    </span>
  );
}
