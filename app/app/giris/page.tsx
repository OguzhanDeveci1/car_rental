import type { Metadata } from "next";
import { Building2, Check, LogIn } from "lucide-react";
import { Button } from "@/components/ui/button";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { RolRozeti } from "@/components/ortak/rol-rozeti";
import { Marka } from "@/components/layout/marka";
import { DEMO_KULLANICILAR, KULLANICI_TANIMLARI } from "@/lib/auth/kullanicilar";
import { hatayiCevir, type KullaniciHatasi } from "@/lib/hatalar";
import { demoPersonelleriGetir, type DemoPersonel } from "@/lib/sorgular/personel";
import { girisYap } from "./actions";

export const metadata: Metadata = { title: "Giriş" };

export default async function GirisSayfasi({ searchParams }: PageProps<"/giris">) {
  const { sonra, hata: hataParam } = await searchParams;

  // Kartlardaki ad ve şube veritabanından gelir (personel.db_kullanici).
  let personeller = new Map<string, DemoPersonel>();
  let baglantiHatasi: KullaniciHatasi | null = null;
  try {
    personeller = await demoPersonelleriGetir();
  } catch (e) {
    baglantiHatasi = hatayiCevir(e);
  }

  return (
    <div className="min-h-dvh bg-[radial-gradient(ellipse_at_top_left,var(--kiremit-pastel),transparent_55%)]">
      <main className="mx-auto flex max-w-6xl flex-col px-4 py-10 sm:px-6 lg:py-16">
        <Marka acikZemin />
        <div className="mt-10 max-w-2xl">
          <h1 className="text-4xl font-semibold tracking-tight sm:text-5xl">Hangi kullanıcıyla devam edelim?</h1>
          <p className="mt-3 text-lg text-muted-foreground">
            Uygulama veritabanına her zaman{" "}
            <code className="font-mono text-base text-kiremit-metin" translate="no">
              app_kullanici
            </code>{" "}
            ile bağlanır ve seçtiğiniz kullanıcıya her işlemde{" "}
            <code className="font-mono text-base text-kiremit-metin" translate="no">
              SET LOCAL ROLE
            </code>{" "}
            ile geçer. Yetki, maskeleme ve şube sınırı (RLS) veritabanında uygulanır.
          </p>
        </div>

        {hataParam === "gecersiz" && (
          <HataKutusu
            className="mt-6 max-w-2xl"
            hata={{ tur: "gecersiz", baslik: "Geçersiz kullanıcı", mesaj: "Yalnızca aşağıdaki demo kullanıcılardan biri seçilebilir." }}
          />
        )}
        {baglantiHatasi && <HataKutusu className="mt-6 max-w-2xl" hata={baglantiHatasi} />}

        <ul className="mt-10 grid gap-5 sm:grid-cols-2 xl:grid-cols-4">
          {DEMO_KULLANICILAR.map((k) => {
            const tanim = KULLANICI_TANIMLARI[k];
            const p = personeller.get(k);
            const baslikId = `kart-${k}`;
            return (
              <li key={k}>
                <form
                  action={girisYap}
                  aria-labelledby={baslikId}
                  className="group flex h-full flex-col rounded-2xl border border-border bg-card p-5 shadow-sicak transition-[box-shadow,transform,border-color] duration-200 focus-within:border-kiremit hover:-translate-y-0.5 hover:border-kiremit-acik hover:shadow-sicak-lg"
                >
                  <input type="hidden" name="kullanici" value={k} />
                  {typeof sonra === "string" && <input type="hidden" name="sonra" value={sonra} />}
                  <div className="flex items-start justify-between gap-3">
                    <span
                      aria-hidden="true"
                      className="grid size-12 place-items-center rounded-xl bg-kiremit-pastel font-heading text-lg font-semibold text-kiremit-en-koyu"
                    >
                      {p ? `${p.ad[0]}${p.soyad[0]}` : k.slice(0, 2).toUpperCase()}
                    </span>
                    <RolRozeti rol={tanim.rol} />
                  </div>
                  <h2 id={baslikId} className="mt-4 text-xl font-semibold">
                    {p ? `${p.ad} ${p.soyad}` : tanim.rolEtiketi}
                  </h2>
                  <p className="font-mono text-xs text-muted-foreground" translate="no">
                    {k} · {tanim.dbRolu}
                  </p>
                  <p className="mt-3 flex items-center gap-1.5 text-sm text-muted-foreground">
                    <Building2 aria-hidden="true" className="size-4 shrink-0 text-taupe" />
                    {tanim.rol === "sube_personeli" ? (p?.sube_adi ?? "Şube bilgisi yok") : "Tüm şubeler"}
                  </p>
                  <ul className="mt-4 flex flex-1 flex-col gap-2 border-t border-border pt-4 text-sm">
                    {tanim.yetkiOzeti.map((y) => (
                      <li key={y} className="flex gap-2">
                        <Check aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-basari" />
                        <span>{y}</span>
                      </li>
                    ))}
                  </ul>
                  <Button type="submit" className="mt-5 w-full gap-2" size="lg">
                    <LogIn aria-hidden="true" />
                    {p ? `${p.ad} olarak giriş yap` : `${k} olarak giriş yap`}
                  </Button>
                </form>
              </li>
            );
          })}
        </ul>

        <p className="mt-10 max-w-3xl text-sm text-muted-foreground">
          Demo seviyesinde kimlik doğrulama: Seçilen kullanıcı imzalı (HMAC-SHA256), httpOnly bir cookie&apos;de tutulur. Şifre
          sorulmaz; uygulamanın kendisi veritabanına şifreyle bağlanır.
        </p>
      </main>
    </div>
  );
}
