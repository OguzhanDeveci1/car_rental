import type { Metadata } from "next";
import { Download, Info, ReceiptText, Wallet } from "lucide-react";
import { Button } from "@/components/ui/button";
import { BosDurum } from "@/components/ortak/bos-durum";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { KpiKarti, KpiYetkisiz } from "@/components/ortak/kpi-karti";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { YetkiYok } from "@/components/ortak/yetki-yok";
import { GelirCizgiGrafigi } from "@/components/grafikler/gelir-cizgi-grafigi";
import { seriler, subeRengi } from "@/components/grafikler/gelir-verisi";
import { BakiyeTablosu } from "@/components/raporlar/bakiye-tablosu";
import { GelirCubukGrafigi } from "@/components/raporlar/gelir-cubuk-grafigi";
import { YenileDugmesi } from "@/components/raporlar/yenile-dugmesi";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { ayAdi, bugunISO, goreli, kisaPara, para, sayi, tarihSaat } from "@/lib/bicim";
import { sonYenileme } from "@/lib/rapor-durumu";
import { rolIleOku } from "@/lib/sorgular/oku";
import { bakiyeler, raporAylari } from "@/lib/sorgular/raporlar";

export const metadata: Metadata = { title: "Raporlar" };

export default async function RaporlarSayfasi() {
  const oturum = await oturumuZorunluKil();
  const [aylar, bakiye] = await Promise.all([rolIleOku(oturum.kullanici, raporAylari), rolIleOku(oturum.kullanici, bakiyeler)]);
  // Şube personeli: mv_sube_aylik_gelir'de SELECT yok → veritabanının reddi.
  if (aylar.durum === "yetkisiz") return <YetkiYok hata={aylar.hata} kullanici={oturum.kullanici} />;

  const yonetici = oturum.rol === "yonetici";
  const buAy = bugunISO().slice(0, 7) + "-01";
  const tamamlanan = aylar.durum === "tamam" ? aylar.veri.filter((r) => r.ay < buAy) : [];
  const devamEden = aylar.durum === "tamam" ? aylar.veri.filter((r) => r.ay === buAy) : [];
  const s = seriler(tamamlanan);
  const ayListesi = [...new Set(tamamlanan.map((r) => r.ay))].sort().reverse();
  const hucre = new Map(tamamlanan.map((r) => [`${r.ay}|${r.sube_id}`, r]));
  const subeToplamlari = s.map((seri) => {
    const satirlar = tamamlanan.filter((r) => r.sube_id === seri.id);
    return {
      sube_id: seri.id,
      kisaAd: seri.kisaAd,
      gelir: satirlar.reduce((a, r) => a + r.toplam_gelir, 0),
      kiralama: satirlar.reduce((a, r) => a + r.kiralama_sayisi, 0),
    };
  });
  const genelToplam = subeToplamlari.reduce((a, x) => a + x.gelir, 0);
  const son = sonYenileme();

  return (
    <>
      <SayfaBasligi
        baslik="Raporlar"
        aciklama="Şube bazında aylık gelir, materialized view'dan okunur: hesap önceden yapılmıştır, sayfa hızlı açılır. Veri, son yenilemedeki hâlini gösterir."
        nesneler={["mv_sube_aylik_gelir", "v_odeme_ozeti", ...(yonetici ? ["REFRESH MATERIALIZED VIEW CONCURRENTLY"] : [])]}
        eylem={
          <div className="flex flex-wrap gap-2">
            {yonetici && <YenileDugmesi />}
            <Button asChild size="lg" className="gap-1.5">
              <a href="/raporlar/csv" download>
                <Download aria-hidden="true" />
                CSV indir
              </a>
            </Button>
          </div>
        }
      />

      <p className="mb-6 flex items-start gap-2 rounded-xl border border-border bg-card px-4 py-3 text-sm shadow-sicak">
        <Info aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-bilgi" />
        <span>
          {son ? (
            <>
              Son yenileme: <strong className="tabular">{tarihSaat(son.zaman)}</strong> ({goreli(new Date(son.zaman))}, {son.kullanici}, {sayi(son.sureMs)} ms).{" "}
            </>
          ) : (
            <>Bu uygulama oturumunda rapor henüz yenilenmedi; veri, veritabanı kurulumundaki ya da son elle yenilemedeki hâlindedir. </>
          )}
          <span className="text-muted-foreground">
            PostgreSQL MV&apos;nin yenilenme zamanını kaydetmez; zamanı uygulama tutar ve sunucu yeniden başlatılınca sıfırlanır.
            {!yonetici && " Yenileme yetkisi (MAINTAIN) yalnızca yöneticidedir."}
          </span>
        </span>
      </p>

      {aylar.durum === "hata" ? (
        <HataKutusu hata={aylar.hata} />
      ) : tamamlanan.length === 0 ? (
        <BosDurum ikon={Wallet} baslik="Rapor verisi yok" aciklama="Materialized view boş görünüyor. Yönetici olarak raporu yenileyebilirsiniz." />
      ) : (
        <>
          <section aria-label="Özet" className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
            <KpiKarti etiket="Son 12 ayın geliri" deger={kisaPara(genelToplam)} aciklama={para(genelToplam)} ikon={Wallet} kaynak="mv_sube_aylik_gelir" />
            <KpiKarti
              etiket="Son 12 ayda kiralama"
              deger={sayi(subeToplamlari.reduce((a, x) => a + x.kiralama, 0))}
              aciklama="Tamamlanan ve aktif kiralamalar"
              ikon={ReceiptText}
              kaynak="mv_sube_aylik_gelir"
            />
            <KpiKarti
              etiket="Bu ay (devam ediyor)"
              deger={kisaPara(devamEden.reduce((a, r) => a + r.toplam_gelir, 0))}
              aciklama={`${ayAdi(buAy)} · grafiklere dahil değil`}
              ikon={Wallet}
              vurgu="bilgi"
              kaynak="mv_sube_aylik_gelir"
            />
            {bakiye.durum === "tamam" ? (
              <KpiKarti
                etiket="Tahsil edilmemiş"
                deger={kisaPara(bakiye.veri.reduce((a, b) => a + b.kalan_bakiye, 0))}
                aciklama={`${sayi(bakiye.veri.length)} kiralamada ödeme eksik`}
                ikon={ReceiptText}
                vurgu="uyari"
                href="#bakiye"
                kaynak="v_odeme_ozeti"
              />
            ) : (
              <KpiYetkisiz etiket="Tahsil edilmemiş" kaynak="v_odeme_ozeti" />
            )}
          </section>

          <div className="mt-6 grid gap-6 xl:grid-cols-2">
            <section aria-labelledby="cubuk-baslik" className="min-w-0 rounded-xl border border-border bg-card p-5 shadow-sicak">
              <h2 id="cubuk-baslik" className="text-xl font-semibold">
                Şubelere göre gelir
              </h2>
              <p className="mt-0.5 mb-4 text-sm text-muted-foreground">Tamamlanmış son 12 ayın toplamı</p>
              <GelirCubukGrafigi veri={subeToplamlari} baslik="Tamamlanmış son 12 ayda şubelere göre toplam gelir" />
            </section>
            <section aria-labelledby="cizgi-baslik" className="min-w-0 rounded-xl border border-border bg-card p-5 shadow-sicak">
              <h2 id="cizgi-baslik" className="text-xl font-semibold">
                Aylık gelir eğilimi
              </h2>
              <p className="mt-0.5 mb-4 text-sm text-muted-foreground">Tamamlanmış son 12 ay, şube bazında</p>
              <GelirCizgiGrafigi veri={tamamlanan} baslik="Tamamlanmış son 12 ayda şube bazında aylık gelir" />
            </section>
          </div>

          <section aria-labelledby="tablo-baslik" className="mt-6 min-w-0 rounded-xl border border-border bg-card shadow-sicak">
            <div className="p-5 pb-3">
              <h2 id="tablo-baslik" className="text-xl font-semibold">
                Şube × ay
              </h2>
              <p className="mt-0.5 text-sm text-muted-foreground">Aylık gelir (kiralama + ceza). Satırlar yeniden eskiye.</p>
            </div>
            <div className="relative overflow-x-auto">
              <table className="w-full min-w-[900px] border-collapse text-sm">
                <caption className="sr-only">Şube ve aya göre gelir tablosu</caption>
                <thead>
                  <tr className="border-y border-border bg-muted/50 text-xs font-semibold tracking-wide text-muted-foreground uppercase">
                    <th scope="col" className="px-4 py-2.5 text-left">
                      Ay
                    </th>
                    {s.map((seri) => (
                      <th key={seri.id} scope="col" className="px-4 py-2.5 text-right">
                        <span className="inline-flex items-center gap-1.5">
                          <span aria-hidden="true" className="size-2 rounded-sm" style={{ background: subeRengi(seri.id) }} />
                          {seri.kisaAd}
                        </span>
                      </th>
                    ))}
                    <th scope="col" className="px-4 py-2.5 text-right">
                      Toplam
                    </th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-border">
                  {ayListesi.map((ay) => {
                    const toplam = s.reduce((a, seri) => a + (hucre.get(`${ay}|${seri.id}`)?.toplam_gelir ?? 0), 0);
                    return (
                      <tr key={ay} className="hover:bg-muted/40">
                        <th scope="row" className="px-4 py-2.5 text-left font-medium capitalize">
                          {ayAdi(ay)}
                        </th>
                        {s.map((seri) => {
                          const h = hucre.get(`${ay}|${seri.id}`);
                          return (
                            <td key={seri.id} className="px-4 py-2.5 text-right tabular">
                              {h ? para(h.toplam_gelir) : "—"}
                              {h && <span className="block text-xs text-muted-foreground">{sayi(h.kiralama_sayisi)} kiralama</span>}
                            </td>
                          );
                        })}
                        <td className="px-4 py-2.5 text-right font-semibold tabular">{para(toplam)}</td>
                      </tr>
                    );
                  })}
                </tbody>
                <tfoot>
                  <tr className="border-t-2 border-border bg-muted/40 font-semibold">
                    <th scope="row" className="px-4 py-2.5 text-left">
                      12 ay toplamı
                    </th>
                    {subeToplamlari.map((x) => (
                      <td key={x.sube_id} className="px-4 py-2.5 text-right tabular">
                        {para(x.gelir)}
                      </td>
                    ))}
                    <td className="px-4 py-2.5 text-right tabular">{para(genelToplam)}</td>
                  </tr>
                </tfoot>
              </table>
            </div>
          </section>
        </>
      )}

      <section id="bakiye" aria-labelledby="bakiye-baslik" className="mt-8 scroll-mt-24">
        <h2 id="bakiye-baslik" className="text-xl font-semibold">
          Kalan bakiyeler
        </h2>
        <p className="mt-0.5 mb-4 text-sm text-muted-foreground">
          v_odeme_ozeti: beklenen tutar (kiralama + ceza) ile ödenen tutarın farkı. Aktif kiralamaların ödemesi iadede alınır.
        </p>
        {bakiye.durum === "tamam" ? (
          <BakiyeTablosu veri={bakiye.veri} />
        ) : bakiye.durum === "yetkisiz" ? (
          <KpiYetkisiz etiket="Kalan bakiyeler" kaynak="v_odeme_ozeti" />
        ) : (
          <HataKutusu hata={bakiye.hata} />
        )}
      </section>
    </>
  );
}
