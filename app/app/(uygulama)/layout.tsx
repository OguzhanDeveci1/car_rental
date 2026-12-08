import { KenarMenu } from "@/components/layout/kenar-menu";
import { Marka } from "@/components/layout/marka";
import { UstBar } from "@/components/layout/ust-bar";
import { oturumuZorunluKil } from "@/lib/auth/oturum";

// Giriş yapılmış sayfaların ortak kabuğu: masaüstünde sabit kenar çubuğu,
// tablet/telefonda çekmece (UstBar → MobilMenu).
export default async function UygulamaDuzeni({ children }: LayoutProps<"/">) {
  const oturum = await oturumuZorunluKil();

  return (
    <div className="min-h-dvh lg:grid lg:grid-cols-[17rem_1fr] lg:bg-[linear-gradient(to_right,var(--sidebar)_17rem,transparent_17rem)]">
      <a
        href="#icerik"
        className="sr-only z-50 rounded-lg bg-kiremit px-4 py-2 text-bej-acik focus:not-sr-only focus:fixed focus:top-3 focus:left-3"
      >
        İçeriğe geç
      </a>
      <aside className="hidden lg:sticky lg:top-0 lg:flex lg:h-dvh lg:flex-col lg:bg-sidebar lg:px-4 lg:py-6">
        <div className="px-2">
          <Marka />
        </div>
        <div className="mt-8 flex-1 overflow-y-auto overscroll-contain">
          <KenarMenu rol={oturum.rol} />
        </div>
        <p className="mt-4 border-t border-sidebar-border px-2 pt-4 text-[0.7rem] leading-relaxed text-kiremit-pastel">
          Bağlantı: <span className="font-mono" translate="no">app_kullanici</span> →{" "}
          <span className="font-mono" translate="no">SET LOCAL ROLE {oturum.kullanici}</span>
        </p>
      </aside>
      <div className="flex min-w-0 flex-col">
        <UstBar oturum={oturum} />
        <main id="icerik" tabIndex={-1} className="flex-1 px-4 py-6 outline-none sm:px-6 lg:px-8 lg:py-8">
          <div className="mx-auto w-full max-w-7xl">{children}</div>
        </main>
      </div>
    </div>
  );
}
