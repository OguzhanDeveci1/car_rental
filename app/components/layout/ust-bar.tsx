import { ArrowLeftRight, Building2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { RolRozeti } from "@/components/ortak/rol-rozeti";
import { cikisYap } from "@/app/giris/actions";
import type { Oturum } from "@/lib/auth/oturum";
import { MobilMenu } from "./mobil-menu";

export function UstBar({ oturum }: { oturum: Oturum }) {
  const p = oturum.personel;
  const adSoyad = p ? `${p.ad} ${p.soyad}` : oturum.kullanici;
  const basHarfler = p ? `${p.ad[0]}${p.soyad[0]}` : oturum.kullanici.slice(0, 2).toUpperCase();
  const subeMetni = oturum.rol === "sube_personeli" ? p?.sube_adi : "Tüm şubeler";

  return (
    <header className="sticky top-0 z-30 border-b border-border bg-bej/90 backdrop-blur supports-[backdrop-filter]:bg-bej/75">
      <div className="flex h-16 items-center gap-3 px-4 sm:px-6 lg:px-8">
        <MobilMenu rol={oturum.rol} />
        <div className="ml-auto flex min-w-0 items-center gap-3">
          <div className="hidden min-w-0 items-center gap-1.5 text-sm text-muted-foreground md:flex">
            <Building2 aria-hidden="true" className="size-4 shrink-0 text-taupe" />
            <span className="truncate">{subeMetni}</span>
          </div>
          <div className="flex min-w-0 items-center gap-2.5 rounded-xl border border-border bg-card py-1 pr-3 pl-1 shadow-sicak-sm">
            <span
              aria-hidden="true"
              className="grid size-8 shrink-0 place-items-center rounded-lg bg-kiremit-pastel font-heading text-sm font-semibold text-kiremit-en-koyu"
            >
              {basHarfler}
            </span>
            <div className="min-w-0 leading-tight">
              <p className="truncate text-sm font-semibold">{adSoyad}</p>
              <p className="truncate font-mono text-[0.7rem] text-muted-foreground" translate="no">
                {oturum.kullanici}
              </p>
            </div>
            <RolRozeti rol={oturum.rol} className="hidden sm:inline-flex" />
          </div>
          <form action={cikisYap}>
            <Button type="submit" variant="outline" className="gap-2">
              <ArrowLeftRight aria-hidden="true" />
              <span className="hidden sm:inline">Kullanıcı değiştir</span>
              <span className="sr-only sm:hidden">Kullanıcı değiştir</span>
            </Button>
          </form>
        </div>
      </div>
    </header>
  );
}
