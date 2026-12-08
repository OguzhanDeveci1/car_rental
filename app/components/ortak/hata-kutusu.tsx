import { OctagonAlert } from "lucide-react";
import type { KullaniciHatasi } from "@/lib/hatalar";
import { cn } from "@/lib/utils";

/** Satır içi hata kutusu (bir bölüm yüklenemediğinde ya da form hatasında). */
export function HataKutusu({ hata, className, children }: { hata: KullaniciHatasi; className?: string; children?: React.ReactNode }) {
  const uyari = hata.tur === "yetki" || hata.tur === "cakisma" || hata.tur === "kural" || hata.tur === "durum";
  return (
    <div
      role="alert"
      className={cn(
        "flex gap-3 rounded-xl border p-4 text-sm",
        uyari ? "border-uyari/40 bg-uyari-zemin text-foreground" : "border-hata/30 bg-hata-zemin text-foreground",
        className,
      )}
    >
      <OctagonAlert aria-hidden="true" className={cn("mt-0.5 size-5 shrink-0", uyari ? "text-uyari-metin" : "text-hata")} />
      <div className="min-w-0">
        <p className="font-semibold">{hata.baslik}</p>
        <p className="mt-0.5 kirilabilir">{hata.mesaj}</p>
        {hata.ipucu && <p className="mt-1 text-muted-foreground kirilabilir">{hata.ipucu}</p>}
        {hata.kod && (
          <p className="mt-1.5 font-mono text-[0.7rem] text-muted-foreground" translate="no">
            SQLSTATE {hata.kod}
          </p>
        )}
        {children}
      </div>
    </div>
  );
}
