"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { cn } from "@/lib/utils";
import type { UygulamaRolu } from "@/lib/auth/kullanicilar";
import { GRUP_BASLIKLARI, roleGoreMenu, type MenuOgesi } from "./navigasyon";

/** Kenar çubuğu ve mobil çekmecede ortak kullanılan menü listesi. */
export function KenarMenu({ rol, tiklaninca }: { rol: UygulamaRolu; tiklaninca?: () => void }) {
  const yol = usePathname();
  const ogeler = roleGoreMenu(rol);
  const gruplar = (Object.keys(GRUP_BASLIKLARI) as MenuOgesi["grup"][])
    .map((g) => ({ grup: g, ogeler: ogeler.filter((o) => o.grup === g) }))
    .filter((g) => g.ogeler.length > 0);

  return (
    <nav aria-label="Ana menü" className="flex flex-col gap-6">
      {gruplar.map(({ grup, ogeler }) => (
        <div key={grup}>
          <h2 className="mb-2 px-3 font-sans text-[0.7rem] font-semibold tracking-[0.12em] text-kiremit-pastel uppercase">
            {GRUP_BASLIKLARI[grup]}
          </h2>
          <ul className="flex flex-col gap-0.5">
            {ogeler.map((o) => {
              const aktif = yol === o.href || (o.href !== "/panel" && yol.startsWith(o.href + "/"));
              const Ikon = o.ikon;
              return (
                <li key={o.href}>
                  <Link
                    href={o.href}
                    onClick={tiklaninca}
                    aria-current={aktif ? "page" : undefined}
                    className={cn(
                      "group flex min-h-10 items-center gap-3 rounded-lg px-3 py-2 text-sm font-medium text-sidebar-foreground/90 transition-[background-color,color] duration-150",
                      "hover:bg-sidebar-accent hover:text-sidebar-foreground focus-visible:outline-sidebar-ring",
                      aktif && "bg-sidebar-primary text-sidebar-primary-foreground shadow-sicak-sm hover:bg-sidebar-primary hover:text-sidebar-primary-foreground",
                    )}
                  >
                    <Ikon
                      aria-hidden="true"
                      className={cn("size-4.5 shrink-0", aktif ? "text-kiremit" : "text-kiremit-pastel group-hover:text-sidebar-foreground")}
                    />
                    <span className="truncate">{o.etiket}</span>
                  </Link>
                </li>
              );
            })}
          </ul>
        </div>
      ))}
    </nav>
  );
}
