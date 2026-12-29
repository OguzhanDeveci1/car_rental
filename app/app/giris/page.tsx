import type { Metadata } from "next";
import { Building2, Check, LogIn } from "lucide-react";
import { Button } from "@/components/ui/button";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { RolRozeti } from "@/components/ortak/rol-rozeti";
import { Marka } from "@/components/layout/marka";
import { KULLANICI_TANIMLARI, ROL_TANIMLARI } from "@/lib/auth/kullanicilar";
import { hatayiCevir, type KullaniciHatasi } from "@/lib/hatalar";
import { demoPersonelleriGetir, type DemoPersonel } from "@/lib/sorgular/personel";
import { girisYap } from "./actions";

export const metadata: Metadata = { title: "Giriş" };

export default async function GirisSayfasi({ searchParams }: PageProps<"/giris">) {
  const { sonra, hata: hataParam } = await searchParams;

  // Kartlardaki ad ve şube veritabanından gelir (personel.db_kullanici).
  let personeller: DemoPersonel[] = [];
  let baglantiHatasi: KullaniciHatasi | null = null;
  try {
    personeller = await demoPersonelleriGetir();
  } catch (e) {
    baglantiHatasi = hatayiCevir(e);
  }

  // Sorgu şubeye ve personel numarasına göre sıralı gelir (yönetici başta).
  const subeler: { id: number; ad: string; personeller: DemoPersonel[] }[] = [];
  for (const p of personeller) {
    let sube = subeler.find((s) => s.id === p.sube_id);
    if (!sube) subeler.push((sube = { id: p.sube_id, ad: p.sube_adi, personeller: [] }));
    sube.personeller.push(p);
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

        <section aria-labelledby="roller-baslik" className="mt-10">
          <h2 id="roller-baslik" className="text-2xl font-semibold">
            Roller ne yapabilir?
          </h2>
          <ul className="mt-4 grid gap-4 md:grid-cols-3">
            {Object.values(ROL_TANIMLARI).map((r) => (
              <li key={r.rol} className="rounded-xl border border-border bg-card p-4">
                <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
                  <RolRozeti rol={r.rol} />
                  <span className="font-mono text-xs text-muted-foreground" translate="no">
                    {r.dbRolu}
                  </span>
                </div>
                <ul className="mt-3 flex flex-col gap-2 text-sm">
                  {r.yetkiOzeti.map((y) => (
                    <li key={y} className="flex gap-2">
                      <Check aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-basari" />
                      <span>{y}</span>
                    </li>
                  ))}
                </ul>
              </li>
            ))}
          </ul>
        </section>

        {subeler.map((s) => (
          <section key={s.id} aria-labelledby={`sube-${s.id}`} className="mt-10">
            <h2 id={`sube-${s.id}`} className="flex items-center gap-2 text-2xl font-semibold">
              <Building2 aria-hidden="true" className="size-5 shrink-0 text-taupe" />
              {s.ad}
            </h2>
            <ul className="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
              {s.personeller.map((p) => (
                <li key={p.kullanici}>
                  <form
                    action={girisYap}
                    className="flex h-full items-center gap-3 rounded-xl border border-border bg-card p-4 shadow-sicak transition-colors focus-within:border-kiremit hover:border-kiremit-acik"
                  >
                    <input type="hidden" name="kullanici" value={p.kullanici} />
                    {typeof sonra === "string" && <input type="hidden" name="sonra" value={sonra} />}
                    <div className="min-w-0 flex-1">
                      <h3 className="text-lg font-semibold wrap-anywhere">
                        {p.ad} {p.soyad}
                      </h3>
                      <p className="mb-2 font-mono text-xs text-muted-foreground wrap-anywhere" translate="no">
                        {p.kullanici}
                      </p>
                      <RolRozeti rol={KULLANICI_TANIMLARI[p.kullanici].rol} />
                    </div>
                    <Button type="submit" size="lg" className="shrink-0 gap-2">
                      <LogIn aria-hidden="true" />
                      Giriş yap
                      <span className="sr-only">
                        : {p.ad} {p.soyad}, {p.kullanici}
                      </span>
                    </Button>
                  </form>
                </li>
              ))}
            </ul>
          </section>
        ))}

        <p className="mt-10 max-w-3xl text-sm text-muted-foreground">
          Demo seviyesinde kimlik doğrulama: Seçilen kullanıcı imzalı (HMAC-SHA256), httpOnly bir cookie&apos;de tutulur. Şifre
          sorulmaz; uygulamanın kendisi veritabanına şifreyle bağlanır.
        </p>
      </main>
    </div>
  );
}
