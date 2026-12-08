import { sayi } from "@/lib/bicim";
import { cn } from "@/lib/utils";

const ESIK = 10_000; // Kural 9: her 10.000 km'de bir bakım

/**
 * Son bakımdan beri gidilen km'nin 10.000 km eşiğine oranı.
 * Durum yalnızca renkle değil metinle de verilir (kalan / aşılan km).
 */
export function BakimCubugu({ gidilen, plaka }: { gidilen: number; plaka: string }) {
  const oran = Math.min(gidilen / ESIK, 1);
  const asildi = gidilen >= ESIK;
  const kalan = ESIK - gidilen;
  return (
    <div className="min-w-44">
      <div
        role="progressbar"
        aria-label={`${plaka}: son bakımdan beri ${sayi(gidilen)} km`}
        aria-valuemin={0}
        aria-valuemax={ESIK}
        aria-valuenow={Math.min(gidilen, ESIK)}
        aria-valuetext={asildi ? `Eşik ${sayi(-kalan)} km aşıldı` : `${sayi(kalan)} km kaldı`}
        className="h-2.5 w-full overflow-hidden rounded-full bg-muted"
      >
        <div className={cn("h-full rounded-full", asildi ? "bg-hata" : oran >= 0.95 ? "bg-uyari" : "bg-basari")} style={{ width: `${oran * 100}%` }} />
      </div>
      <p className={cn("mt-1 text-xs tabular", asildi ? "font-semibold text-hata" : "text-muted-foreground")}>
        {asildi ? `${sayi(-kalan)} km aşıldı` : `${sayi(kalan)} km kaldı`} · {sayi(gidilen)} / {sayi(ESIK)}
      </p>
    </div>
  );
}
