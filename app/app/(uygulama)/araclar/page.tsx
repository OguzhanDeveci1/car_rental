import type { Metadata } from "next";
import Link from "next/link";
import { CarFront, LayoutGrid, Rows3, SlidersHorizontal } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { AracKarti } from "@/components/araclar/arac-karti";
import { AracTablosu } from "@/components/araclar/arac-tablosu";
import { BosDurum } from "@/components/ortak/bos-durum";
import { Alan, Secim } from "@/components/ortak/form-alanlari";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { segmentEtiketi } from "@/components/ortak/segment-rozeti";
import { YetkiYok } from "@/components/ortak/yetki-yok";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { bugunISO, gunSayisi, sayi, tarih } from "@/lib/bicim";
import { aracFiltresiniCoz } from "@/lib/sorgular/arac-filtresi";
import { musaitAraclariAra, SEGMENTLER, subeler, VITESLER, YAKIT_TIPLERI } from "@/lib/sorgular/araclar";
import { rolIleOku } from "@/lib/sorgular/oku";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Müsait araçlar" };

const YAKIT_ETIKET: Record<string, string> = { benzin: "Benzin", dizel: "Dizel", hibrit: "Hibrit", elektrik: "Elektrik" };

export default async function AraclarSayfasi({ searchParams }: PageProps<"/araclar">) {
  const oturum = await oturumuZorunluKil();
  const { filtre, gorunum, ham, tarihHatasi } = aracFiltresiniCoz(await searchParams);

  const okuma = await rolIleOku(oturum.kullanici, async (t) => ({
    araclar: await musaitAraclariAra(t, filtre),
    subeler: await subeler(t),
  }));
  if (okuma.durum === "yetkisiz") return <YetkiYok hata={okuma.hata} kullanici={oturum.kullanici} />;

  const tarihli = Boolean(filtre.baslangic && filtre.bitis);
  const gun = tarihli ? gunSayisi(filtre.baslangic!, filtre.bitis!) : undefined;
  const subePersoneli = oturum.rol === "sube_personeli";
  const bugun = bugunISO();

  // Görünüm geçişi: diğer filtreleri koruyan bağlantılar (URL durumu).
  const gorunumLinki = (g: "kart" | "tablo") => `/araclar?${new URLSearchParams({ ...ham, gorunum: g })}`;
  const filtreVar = Object.entries(ham).some(([k, v]) => k !== "gorunum" && v !== "");

  return (
    <>
      <SayfaBasligi
        baslik="Müsait araçlar"
        aciklama={
          subePersoneli
            ? `${oturum.personel?.sube_adi ?? "Şubenizin"} araçları. Diğer şubelerin araçları RLS ile gizlenir.`
            : "Bugün kiralanabilir araçlar. Tarih seçerseniz her araç için müsaitlik ve toplam fiyat hesaplanır."
        }
        nesneler={["v_musait_araclar", "fn_arac_musait_mi", "fn_kiralama_ucreti", "fn_indirim_orani"]}
      />

      <form method="get" action="/araclar" aria-labelledby="filtre-baslik" className="rounded-xl border border-border bg-card p-4 shadow-sicak sm:p-5">
        <h2 id="filtre-baslik" className="flex items-center gap-2 font-sans text-sm font-semibold">
          <SlidersHorizontal aria-hidden="true" className="size-4 text-taupe" />
          Filtreler
        </h2>
        <input type="hidden" name="gorunum" value={gorunum} />
        <div className="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {!subePersoneli && okuma.durum === "tamam" && (
            <Alan id="f-sube" etiket="Şube">
              <Secim id="f-sube" name="sube" defaultValue={ham.sube ?? ""}>
                <option value="">Tüm şubeler</option>
                {okuma.veri.subeler.map((s) => (
                  <option key={s.sube_id} value={s.sube_id}>
                    {s.ad}
                  </option>
                ))}
              </Secim>
            </Alan>
          )}
          <Alan id="f-baslangic" etiket="Başlangıç tarihi">
            <Input id="f-baslangic" type="date" name="baslangic" min={bugun} defaultValue={ham.baslangic ?? ""} />
          </Alan>
          <Alan id="f-bitis" etiket="Bitiş tarihi">
            <Input id="f-bitis" type="date" name="bitis" min={bugun} defaultValue={ham.bitis ?? ""} />
          </Alan>
          <Alan id="f-segment" etiket="Segment">
            <Secim id="f-segment" name="segment" defaultValue={ham.segment ?? ""}>
              <option value="">Hepsi</option>
              {SEGMENTLER.map((s) => (
                <option key={s} value={s}>
                  {segmentEtiketi(s)}
                </option>
              ))}
            </Secim>
          </Alan>
          <Alan id="f-yakit" etiket="Yakıt">
            <Secim id="f-yakit" name="yakit" defaultValue={ham.yakit ?? ""}>
              <option value="">Hepsi</option>
              {YAKIT_TIPLERI.map((y) => (
                <option key={y} value={y}>
                  {YAKIT_ETIKET[y]}
                </option>
              ))}
            </Secim>
          </Alan>
          <Alan id="f-vites" etiket="Vites">
            <Secim id="f-vites" name="vites" defaultValue={ham.vites ?? ""}>
              <option value="">Hepsi</option>
              {VITESLER.map((v) => (
                <option key={v} value={v}>
                  {v === "manuel" ? "Manuel" : "Otomatik"}
                </option>
              ))}
            </Secim>
          </Alan>
          <fieldset className="flex min-w-0 flex-col gap-1.5">
            <legend className="mb-1.5 text-sm font-medium">Günlük ücret (₺)</legend>
            <div className="flex items-center gap-2">
              <label htmlFor="f-min" className="sr-only">
                En az günlük ücret
              </label>
              <Input id="f-min" type="number" inputMode="numeric" name="min" min={0} step={50} placeholder="En az" defaultValue={ham.min ?? ""} />
              <span aria-hidden="true" className="text-muted-foreground">
                –
              </span>
              <label htmlFor="f-max" className="sr-only">
                En çok günlük ücret
              </label>
              <Input id="f-max" type="number" inputMode="numeric" name="max" min={0} step={50} placeholder="En çok" defaultValue={ham.max ?? ""} />
            </div>
          </fieldset>
        </div>
        <div className="mt-4 flex flex-wrap items-center gap-2">
          <Button type="submit">Araçları göster</Button>
          {filtreVar && (
            <Button asChild variant="ghost">
              <Link href={`/araclar?gorunum=${gorunum}`}>Filtreleri temizle</Link>
            </Button>
          )}
        </div>
      </form>

      {tarihHatasi && (
        <HataKutusu className="mt-4" hata={{ tur: "gecersiz", baslik: "Tarih aralığı kullanılmadı", mesaj: tarihHatasi }} />
      )}

      {okuma.durum === "hata" ? (
        <HataKutusu className="mt-6" hata={okuma.hata} />
      ) : (
        <section aria-labelledby="sonuc-baslik" className="mt-6">
          <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 id="sonuc-baslik" className="text-xl font-semibold">
                {sayi(okuma.veri.araclar.length)} araç
              </h2>
              <p className="text-sm text-muted-foreground" aria-live="polite">
                {tarihli
                  ? `${tarih(filtre.baslangic)} – ${tarih(filtre.bitis)} (${gun} gün) için müsaitlik ve fiyat. ${sayi(
                      okuma.veri.araclar.filter((a) => a.tarihte_musait).length,
                    )} araç bu tarihlerde müsait.`
                  : "Fiyat önizlemesi için tarih seçin."}
              </p>
            </div>
            <nav aria-label="Görünüm" className="inline-flex rounded-lg border border-input bg-card p-0.5">
              {(
                [
                  ["kart", "Kart", LayoutGrid],
                  ["tablo", "Tablo", Rows3],
                ] as const
              ).map(([g, etiket, Ikon]) => (
                <Link
                  key={g}
                  href={gorunumLinki(g)}
                  aria-current={gorunum === g ? "page" : undefined}
                  className={cn(
                    "inline-flex h-8 items-center gap-1.5 rounded-md px-3 text-sm font-medium transition-colors",
                    gorunum === g ? "bg-kiremit text-bej-acik" : "text-muted-foreground hover:bg-muted hover:text-foreground",
                  )}
                >
                  <Ikon aria-hidden="true" className="size-4" />
                  {etiket}
                </Link>
              ))}
            </nav>
          </div>

          {okuma.veri.araclar.length === 0 ? (
            <BosDurum
              ikon={CarFront}
              baslik="Bu filtrelere uyan müsait araç yok"
              aciklama="Segment, yakıt ya da fiyat filtrelerini gevşetmeyi deneyin."
              eylem={
                <Button asChild variant="outline">
                  <Link href="/araclar">Filtreleri temizle</Link>
                </Button>
              }
            />
          ) : gorunum === "tablo" ? (
            <AracTablosu araclar={okuma.veri.araclar} baslangic={filtre.baslangic} bitis={filtre.bitis} />
          ) : (
            <ul className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3 2xl:grid-cols-4">
              {okuma.veri.araclar.map((a) => (
                <li key={a.arac_id} className="flex">
                  <div className="w-full">
                    <AracKarti arac={a} baslangic={filtre.baslangic} bitis={filtre.bitis} gun={gun} />
                  </div>
                </li>
              ))}
            </ul>
          )}
        </section>
      )}
    </>
  );
}
