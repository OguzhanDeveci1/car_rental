import type { Metadata } from "next";
import { EyeOff, Lock, Rows3 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { KodBlogu } from "@/components/ortak/kod-blogu";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { DenemeSonucu, islemMetni, SonucTablosu } from "@/components/guvenlik/deneme-sonucu";
import { demoKullaniciMi, KULLANICI_TANIMLARI, type DemoKullanici } from "@/lib/auth/kullanicilar";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { dene, rlsGorunumu, SORGU } from "@/lib/sorgular/guvenlik";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Güvenlik gösterimi" };

export default async function GuvenlikDemoSayfasi({ searchParams }: PageProps<"/guvenlik-demo">) {
  const oturum = await oturumuZorunluKil();
  const p = await searchParams;
  // C bölümünü çalıştıracak kullanıcı: yalnızca beyaz listeden; yoksa giriş yapan kullanıcı.
  const deneyen: DemoKullanici = typeof p.kullanici === "string" && demoKullaniciMi(p.kullanici) ? p.kullanici : oturum.kullanici;

  const [maskesiz, maskeli, rlsIst, rlsAnk, yetkiSelect, yetkiInsert] = await Promise.all([
    dene("yonetici1", "maskesiz"),
    dene("personel_ist", "maskeli"),
    rlsGorunumu("personel_ist"),
    rlsGorunumu("personel_ank"),
    dene(deneyen, "yetkiSelect"),
    dene(deneyen, "yetkiInsert"),
  ]);

  return (
    <>
      <SayfaBasligi
        baslik="Güvenlik gösterimi"
        aciklama="Yetki, maskeleme ve satır düzeyi güvenlik (RLS) ön yüzde değil veritabanında uygulanır. Aşağıdaki sorgular sabittir; her biri ilgili demo kullanıcının rolüyle (SET LOCAL ROLE) çalışır ve işlem sonunda geri alınır."
        nesneler={["v_musteri_maskeli", "fn_maskele_tc", "fn_maskele_telefon", "fn_maskele_email", "pol_kiralama_sube_personeli", "fn_aktif_kullanici_sube_id"]}
      />

      <nav aria-label="Bölümler" className="mb-6 flex flex-wrap gap-2 text-sm">
        {[
          ["#maskeleme", "A · Maskeleme", EyeOff],
          ["#rls", "B · Satır düzeyi güvenlik", Rows3],
          ["#yetki", "C · Yetki reddi", Lock],
        ].map(([href, etiket, Ikon]) => {
          const I = Ikon as typeof Lock;
          return (
            <a key={href as string} href={href as string} className="inline-flex items-center gap-1.5 rounded-full border border-border bg-card px-3 py-1.5 font-medium transition-colors hover:border-kiremit-acik hover:bg-accent">
              <I aria-hidden="true" className="size-4 text-kiremit-metin" />
              {etiket as string}
            </a>
          );
        })}
      </nav>

      {/* A — Maskeleme */}
      <Bolum id="maskeleme" harf="A" baslik="Maskeleme: aynı müşteriler, iki rol" aciklama="Yönetici musteri tablosunu doğrudan okuyabilir. Şube personelinin bu tabloda hiçbir yetkisi yoktur; müşterileri yalnızca fn_maskele_* fonksiyonlarını kullanan v_musteri_maskeli view'ından görür.">
        <div className="grid gap-5 xl:grid-cols-2">
          <Taraf kullanici="yonetici1" baslik="Maskesiz (musteri tablosu)">
            <KodBlogu baslik="Çalıştırılan SQL">{islemMetni("yonetici1", SORGU.maskesiz)}</KodBlogu>
            <DenemeSonucu sonuc={maskesiz} />
          </Taraf>
          <Taraf kullanici="personel_ist" baslik="Maskeli (v_musteri_maskeli)">
            <KodBlogu baslik="Çalıştırılan SQL">{islemMetni("personel_ist", SORGU.maskeli)}</KodBlogu>
            <DenemeSonucu sonuc={maskeli} />
          </Taraf>
        </div>
      </Bolum>

      {/* B — RLS */}
      <Bolum
        id="rls"
        harf="B"
        baslik="Satır düzeyi güvenlik: aynı sorgu, iki şube"
        aciklama="İki personel aynı view'ı aynı sorguyla okur. v_aktif_kiralamalar security_invoker = true olduğu için kiralama tablosundaki RLS politikası sorgulayan kullanıcıya göre uygulanır: fn_aktif_kullanici_sube_id() oturumdaki rolün (current_setting('role')) personel kaydından şubeyi bulur."
      >
        <div className="grid gap-5 xl:grid-cols-2">
          {(
            [
              ["personel_ist", rlsIst],
              ["personel_ank", rlsAnk],
            ] as const
          ).map(([k, r]) => (
            <Taraf key={k} kullanici={k} baslik={KULLANICI_TANIMLARI[k].rolEtiketi}>
              <KodBlogu baslik="Çalıştırılan SQL">{islemMetni(k, `${SORGU.rlsKimlik}\n\n${SORGU.rlsSayim}`, false)}</KodBlogu>
              {r.ok ? (
                <>
                  <p className="text-sm">
                    <span className="font-mono">current_user</span> = <strong className="font-mono">{r.kimlik?.rol}</strong>,{" "}
                    <span className="font-mono">fn_aktif_kullanici_sube_id()</span> = <strong className="font-mono">{String(r.kimlik?.sube_id)}</strong>
                  </p>
                  <SonucTablosu kolonlar={["sube_adi", "aktif_kiralama"]} satirlar={r.sayim} />
                  <p className="text-xs text-muted-foreground">
                    {r.sayim.length === 1 ? "Yalnızca kendi şubesinin satırları döndü; diğer şubeler sorguda yokmuş gibi davranılır." : `${r.sayim.length} şubenin satırı döndü.`}
                  </p>
                </>
              ) : (
                <DenemeSonucu sonuc={r} geriAlindi={false} />
              )}
            </Taraf>
          ))}
        </div>
      </Bolum>

      {/* C — Yetki reddi */}
      <Bolum
        id="yetki"
        harf="C"
        baslik="Yetki reddi: permission denied"
        aciklama="Seçilen kullanıcı musteri tablosunu okumayı ve kiralama tablosuna doğrudan satır eklemeyi dener. Kiralama yalnızca sp_kiralama_olustur procedure'ü ile oluşturulabilir; tabloya INSERT yetkisi yalnızca yöneticidedir. Yönetici denemesi başarılı olur ama işlem geri alınır."
      >
        <form method="get" action="/guvenlik-demo#yetki" className="flex flex-wrap items-end gap-3">
          <fieldset>
            <legend className="mb-1.5 text-sm font-medium">Denemeyi yapan kullanıcı</legend>
            <div className="flex flex-wrap gap-2">
              {[...new Set([...ORNEK_KULLANICILAR, oturum.kullanici, deneyen])].map((k) => (
                <label
                  key={k}
                  className="flex cursor-pointer items-center gap-2 rounded-lg border border-input bg-card px-3 py-2 text-sm transition-colors has-[:checked]:border-kiremit has-[:checked]:bg-accent has-[:focus-visible]:ring-3 has-[:focus-visible]:ring-ring/50"
                >
                  <input type="radio" name="kullanici" value={k} defaultChecked={k === deneyen} className="size-4 accent-[var(--kiremit)]" />
                  <span className="font-mono">{k}</span>
                  <span className="text-xs text-muted-foreground">{KULLANICI_TANIMLARI[k].rolEtiketi}</span>
                </label>
              ))}
            </div>
          </fieldset>
          <Button type="submit">Denemeyi çalıştır</Button>
        </form>
        <div className="mt-5 grid gap-5 xl:grid-cols-2">
          <Taraf kullanici={deneyen} baslik="Tabloyu doğrudan okuma">
            <KodBlogu baslik="Çalıştırılan SQL">{islemMetni(deneyen, SORGU.yetkiSelect)}</KodBlogu>
            <DenemeSonucu sonuc={yetkiSelect} />
          </Taraf>
          <Taraf kullanici={deneyen} baslik="Tabloya doğrudan yazma">
            <KodBlogu baslik="Çalıştırılan SQL">{islemMetni(deneyen, SORGU.yetkiInsert)}</KodBlogu>
            <DenemeSonucu sonuc={yetkiInsert} />
          </Taraf>
        </div>
      </Bolum>
    </>
  );
}

/** C bölümünde her rolden örnek; oturumdaki kullanıcı ayrıca eklenir. */
const ORNEK_KULLANICILAR: DemoKullanici[] = ["yonetici1", "personel_ist", "personel_ank", "muhasebe1"];

function Bolum({ id, harf, baslik, aciklama, children }: { id: string; harf: string; baslik: string; aciklama: string; children: React.ReactNode }) {
  return (
    <section id={id} aria-labelledby={`${id}-baslik`} className="mb-8 scroll-mt-24 rounded-xl border border-border bg-card p-5 shadow-sicak sm:p-6">
      <div className="flex items-start gap-3">
        <span aria-hidden="true" className="grid size-9 shrink-0 place-items-center rounded-xl bg-kiremit font-heading text-lg font-semibold text-bej-acik">
          {harf}
        </span>
        <div className="min-w-0">
          <h2 id={`${id}-baslik`} className="text-2xl font-semibold">
            {baslik}
          </h2>
          <p className="mt-1 max-w-4xl text-sm text-muted-foreground">{aciklama}</p>
        </div>
      </div>
      <div className="mt-5">{children}</div>
    </section>
  );
}

function Taraf({ kullanici, baslik, children }: { kullanici: string; baslik: string; children: React.ReactNode }) {
  return (
    <div className={cn("grid min-w-0 content-start gap-3 rounded-xl border border-border bg-background/60 p-4")}>
      <h3 className="flex flex-wrap items-center gap-2 font-sans text-base font-semibold">
        <span className="rounded-md bg-kahve px-2 py-0.5 font-mono text-xs text-bej-acik">{kullanici}</span>
        {baslik}
      </h3>
      {children}
    </div>
  );
}
