import { BadgePercent } from "lucide-react";
import { para } from "@/lib/bicim";

/**
 * Seçilen tarihler için toplam fiyat (fn_kiralama_ucreti). İndirim varsa
 * (7+ gün %10, 30+ gün %20 — Kural 5) indirimsiz tutar üstü çizili gösterilir
 * ve indirim oranı rozetle vurgulanır.
 */
export function FiyatOnizleme({
  toplam,
  gunlukUcret,
  gun,
  indirimOrani,
}: {
  toplam: number;
  gunlukUcret: number;
  gun: number;
  indirimOrani: number;
}) {
  const indirimsiz = gunlukUcret * gun;
  return (
    <div className="min-w-0">
      <div className="flex flex-wrap items-baseline gap-x-2">
        <span className="text-lg font-semibold tabular">{para(toplam)}</span>
        {indirimOrani > 0 && (
          <s className="text-sm text-muted-foreground tabular" aria-label={`İndirimsiz tutar ${para(indirimsiz)}`}>
            {para(indirimsiz)}
          </s>
        )}
      </div>
      <p className="text-xs text-muted-foreground">
        {gun} gün × {para(gunlukUcret)}
      </p>
      {indirimOrani > 0 && (
        <span className="mt-1.5 inline-flex items-center gap-1 rounded-full bg-basari-zemin px-2 py-0.5 text-xs font-semibold text-basari-metin">
          <BadgePercent aria-hidden="true" className="size-3.5" />%{Math.round(indirimOrani * 100)} indirim · {gun >= 30 ? "30+ gün" : "7+ gün"}
        </span>
      )}
    </div>
  );
}
