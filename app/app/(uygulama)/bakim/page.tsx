import type { Metadata } from "next";
import { CircleAlert, Gauge, ThumbsUp, Wrench } from "lucide-react";
import { BosDurum } from "@/components/ortak/bos-durum";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { KpiKarti } from "@/components/ortak/kpi-karti";
import { Plaka } from "@/components/ortak/plaka";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { YetkiYok } from "@/components/ortak/yetki-yok";
import { BakimCubugu } from "@/components/takip/bakim-cubugu";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { sayi, tarih } from "@/lib/bicim";
import { rolIleOku } from "@/lib/sorgular/oku";
import { bakimiYaklasanlar } from "@/lib/sorgular/takip";

export const metadata: Metadata = { title: "Bakım takibi" };

const DURUM_ETIKET: Record<string, string> = { musait: "Müsait", kirada: "Kirada", bakimda: "Bakımda", pasif: "Pasif" };

export default async function BakimSayfasi() {
  const oturum = await oturumuZorunluKil();
  const okuma = await rolIleOku(oturum.kullanici, bakimiYaklasanlar);
  if (okuma.durum === "yetkisiz") return <YetkiYok hata={okuma.hata} kullanici={oturum.kullanici} />;

  const gecikmis = okuma.durum === "tamam" ? okuma.veri.filter((a) => a.bakim_durumu === "gecikmiş").length : 0;
  return (
    <>
      <SayfaBasligi
        baslik="Bakım takibi"
        aciklama="Her 10.000 km'de bir bakım gerekir (Kural 9). Listede eşiğe 1.000 km'den az kalan ve eşiği aşmış araçlar var. İade sırasında eşik dolarsa sp_arac_iade aracı otomatik olarak bakıma alır."
        nesneler={["v_bakimi_yaklasan_araclar", "sp_arac_iade"]}
      />
      {okuma.durum === "hata" ? (
        <HataKutusu hata={okuma.hata} />
      ) : okuma.veri.length === 0 ? (
        <BosDurum ikon={ThumbsUp} baslik="Bakımı yaklaşan araç yok" aciklama="Tüm araçların bir sonraki bakıma 1.000 km'den fazlası var." />
      ) : (
        <>
          <section aria-label="Özet" className="mb-6 grid gap-4 sm:grid-cols-3">
            <KpiKarti etiket="Listedeki araç" deger={sayi(okuma.veri.length)} ikon={Wrench} kaynak="v_bakimi_yaklasan_araclar" />
            <KpiKarti etiket="Bakımı gecikmiş" deger={sayi(gecikmis)} aciklama="10.000 km eşiği aşılmış" ikon={CircleAlert} vurgu={gecikmis ? "hata" : "basari"} kaynak="bakim_durumu = 'gecikmiş'" />
            <KpiKarti etiket="Bakımı yaklaşan" deger={sayi(okuma.veri.length - gecikmis)} aciklama="Eşiğe 1.000 km'den az kaldı" ikon={Gauge} vurgu="uyari" kaynak="bakim_durumu = 'yaklaşıyor'" />
          </section>
          <div className="overflow-hidden rounded-xl border border-border bg-card shadow-sicak">
            <div className="relative overflow-x-auto">
              <table className="w-full min-w-[760px] border-collapse text-sm">
                <caption className="sr-only">Bakımı yaklaşan ve gecikmiş araçlar, kalan km&apos;ye göre</caption>
                <thead>
                  <tr className="border-b border-border bg-muted/50 text-left text-xs font-semibold tracking-wide text-muted-foreground uppercase">
                    <th scope="col" className="px-4 py-3">Araç</th>
                    <th scope="col" className="px-4 py-3">Şube</th>
                    <th scope="col" className="px-4 py-3">Durum</th>
                    <th scope="col" className="px-4 py-3 text-right">Güncel km</th>
                    <th scope="col" className="px-4 py-3">Son bakım</th>
                    <th scope="col" className="px-4 py-3">Son bakımdan beri</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-border">
                  {okuma.veri.map((a) => (
                    <tr key={a.arac_id} className={a.bakim_durumu === "gecikmiş" ? "bg-hata-zemin/50" : undefined}>
                      <td className="px-4 py-3">
                        <div className="flex flex-col items-start gap-1">
                          <Plaka plaka={a.plaka} />
                          <span className="font-medium">{a.marka_model}</span>
                        </div>
                      </td>
                      <td className="px-4 py-3 whitespace-nowrap">{a.sube_adi.replace(/ Şubesi$/, "")}</td>
                      <td className="px-4 py-3">
                        <span className="rounded-full bg-muted px-2 py-0.5 text-xs font-medium">{DURUM_ETIKET[a.durum] ?? a.durum}</span>
                      </td>
                      <td className="px-4 py-3 text-right tabular">{sayi(a.km)}</td>
                      <td className="px-4 py-3 whitespace-nowrap">
                        {a.son_bakim_tarihi ? (
                          <>
                            <span className="tabular">{tarih(a.son_bakim_tarihi)}</span>
                            <span className="block text-xs text-muted-foreground tabular">{sayi(a.son_bakim_km)} km</span>
                          </>
                        ) : (
                          <span className="text-muted-foreground">Kayıt yok</span>
                        )}
                      </td>
                      <td className="px-4 py-3">
                        <BakimCubugu gidilen={a.son_bakimdan_beri_km} plaka={a.plaka} />
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </>
      )}
    </>
  );
}
