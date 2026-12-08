import type { Metadata } from "next";
import Link from "next/link";
import { AlarmClock, CarFront, ClipboardList, Clock, PartyPopper, Wallet, Wrench, ReceiptText } from "lucide-react";
import { Button } from "@/components/ui/button";
import { BosDurum } from "@/components/ortak/bos-durum";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { KpiKarti, KpiYetkisiz } from "@/components/ortak/kpi-karti";
import { Plaka } from "@/components/ortak/plaka";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { GelirCizgiGrafigi } from "@/components/grafikler/gelir-cizgi-grafigi";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { kisaPara, para, sayi } from "@/lib/bicim";
import { rolIleOku, type Okuma } from "@/lib/sorgular/oku";
import {
  aktifKiralamaOzeti,
  bakimOzeti,
  bakiyeOzeti,
  buAyinGeliri,
  enCokGecikenler,
  gecikenSayisi,
  musaitAracSayisi,
  son12AyGelir,
} from "@/lib/sorgular/panel";

export const metadata: Metadata = { title: "Gösterge paneli" };

export default async function PanelSayfasi() {
  const oturum = await oturumuZorunluKil();
  const k = oturum.kullanici;
  const operasyon = oturum.rol !== "muhasebe";
  const finans = oturum.rol !== "sube_personeli";

  // Rolün göreceği bölümler sorgulanır; her biri ayrı işlem (bağımsız yetki).
  const yok = Promise.resolve(null);
  const [aktif, geciken, musait, bakim, gecikenler, gelir, buAy, bakiye] = await Promise.all([
    operasyon ? rolIleOku(k, aktifKiralamaOzeti) : yok,
    operasyon ? rolIleOku(k, gecikenSayisi) : yok,
    operasyon ? rolIleOku(k, musaitAracSayisi) : yok,
    operasyon ? rolIleOku(k, bakimOzeti) : yok,
    operasyon ? rolIleOku(k, enCokGecikenler) : yok,
    finans ? rolIleOku(k, son12AyGelir) : yok,
    finans ? rolIleOku(k, buAyinGeliri) : yok,
    finans ? rolIleOku(k, bakiyeOzeti) : yok,
  ]);

  const subeMetni =
    oturum.rol === "sube_personeli" ? `${oturum.personel?.sube_adi ?? "Şubeniz"} verileri (RLS ile yalnızca kendi şubeniz).` : "Tüm şubelerin verileri.";

  return (
    <>
      <SayfaBasligi
        baslik={`Merhaba, ${oturum.personel?.ad ?? oturum.kullanici}`}
        aciklama={subeMetni}
        nesneler={[
          ...(operasyon ? ["v_aktif_kiralamalar", "v_geciken_iadeler", "v_musait_araclar", "v_bakimi_yaklasan_araclar"] : []),
          ...(finans ? ["mv_sube_aylik_gelir", "v_odeme_ozeti"] : []),
        ]}
        eylem={
          operasyon ? (
            <Button asChild size="lg">
              <Link href="/kiralama/yeni">Yeni kiralama</Link>
            </Button>
          ) : (
            <Button asChild size="lg" variant="outline">
              <Link href="/raporlar">Raporlara git</Link>
            </Button>
          )
        }
      />

      <section aria-label="Göstergeler" className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        {aktif && (
          <Kpi okuma={aktif} etiket="Aktif kiralama" kaynak="v_aktif_kiralamalar">
            {(v) => (
              <KpiKarti
                etiket="Aktif kiralama"
                deger={sayi(v?.aktif)}
                aciklama={v && v.geciken > 0 ? `${sayi(v.geciken)} tanesinin iadesi gecikmiş` : "Gecikmiş iade yok"}
                ikon={ClipboardList}
                href="/kiralamalar"
                kaynak="v_aktif_kiralamalar"
              />
            )}
          </Kpi>
        )}
        {geciken && (
          <Kpi okuma={geciken} etiket="Geciken iade" kaynak="v_geciken_iadeler">
            {(v) => (
              <KpiKarti
                etiket="Geciken iade"
                deger={sayi(v)}
                aciklama="Bitiş tarihi geçmiş, araç henüz dönmedi"
                ikon={Clock}
                vurgu={v > 0 ? "uyari" : "basari"}
                href="/geciken-iadeler"
                kaynak="v_geciken_iadeler"
              />
            )}
          </Kpi>
        )}
        {musait && (
          <Kpi okuma={musait} etiket="Müsait araç" kaynak="v_musait_araclar">
            {(v) => (
              <KpiKarti etiket="Müsait araç" deger={sayi(v)} aciklama="Bugün kiralanabilir" ikon={CarFront} vurgu="basari" href="/araclar" kaynak="v_musait_araclar" />
            )}
          </Kpi>
        )}
        {bakim && (
          <Kpi okuma={bakim} etiket="Bakımı yaklaşan araç" kaynak="v_bakimi_yaklasan_araclar">
            {(v) => (
              <KpiKarti
                etiket="Bakımı yaklaşan araç"
                deger={sayi(v?.toplam)}
                aciklama={v && v.gecikmis > 0 ? `${sayi(v.gecikmis)} aracın bakımı gecikmiş` : "10.000 km eşiğine 1.000 km'den az kalan"}
                ikon={Wrench}
                vurgu={v && v.gecikmis > 0 ? "hata" : "notr"}
                href="/bakim"
                kaynak="v_bakimi_yaklasan_araclar"
              />
            )}
          </Kpi>
        )}
        {buAy && (
          <Kpi okuma={buAy} etiket="Bu ayın geliri" kaynak="mv_sube_aylik_gelir">
            {(v) => (
              <KpiKarti
                etiket="Bu ayın geliri"
                deger={v ? kisaPara(v.bu_ay) : "—"}
                aciklama={v ? `${para(v.bu_ay)} · geçen ay ${kisaPara(v.gecen_ay)} (ay devam ediyor)` : undefined}
                ikon={Wallet}
                href="/raporlar"
                kaynak="mv_sube_aylik_gelir"
              />
            )}
          </Kpi>
        )}
        {bakiye && (
          <Kpi okuma={bakiye} etiket="Tahsil edilmemiş" kaynak="v_odeme_ozeti">
            {(v) => (
              <KpiKarti
                etiket="Tahsil edilmemiş bakiye"
                deger={v ? kisaPara(v.tutar) : "—"}
                aciklama={`${para(v?.tutar)} · ${sayi(v?.adet)} kiralamada ödeme eksik`}
                ikon={ReceiptText}
                vurgu={v && v.adet > 0 ? "uyari" : "basari"}
                href="/raporlar#bakiye"
                kaynak="v_odeme_ozeti"
              />
            )}
          </Kpi>
        )}
      </section>

      <div className={`mt-6 grid gap-6 ${gelir && gecikenler ? "xl:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)]" : ""}`}>
        {gelir && (
          <section aria-labelledby="gelir-baslik" className="min-w-0 rounded-xl border border-border bg-card p-5 shadow-sicak">
            <h2 id="gelir-baslik" className="text-xl font-semibold">
              Son 12 ayın geliri
            </h2>
            <p className="mt-0.5 mb-4 text-sm text-muted-foreground">Tamamlanmış son 12 ay, şube bazında aylık gelir (kiralama + ceza). Kaynak: materialized view.</p>
            {gelir.durum === "tamam" ? (
              gelir.veri.length > 0 ? (
                <GelirCizgiGrafigi veri={gelir.veri} baslik="Son 12 ayda şube bazında aylık gelir" />
              ) : (
                <BosDurum ikon={Wallet} baslik="Gelir verisi yok" aciklama="Rapor henüz yenilenmemiş olabilir. Raporlar sayfasından yenileyebilirsiniz." />
              )
            ) : (
              <HataKutusu hata={gelir.hata} />
            )}
          </section>
        )}

        {gecikenler && (
          <section aria-labelledby="geciken-baslik" className="min-w-0 rounded-xl border border-border bg-card p-5 shadow-sicak">
            <div className="flex items-start justify-between gap-3">
              <div>
                <h2 id="geciken-baslik" className="text-xl font-semibold">
                  Geciken iadeler
                </h2>
                <p className="mt-0.5 text-sm text-muted-foreground">En uzun süredir gecikenler</p>
              </div>
              <Button asChild variant="outline" size="sm">
                <Link href="/geciken-iadeler">Tümü</Link>
              </Button>
            </div>
            {gecikenler.durum !== "tamam" ? (
              <HataKutusu hata={gecikenler.hata} className="mt-4" />
            ) : gecikenler.veri.length === 0 ? (
              <div className="mt-4">
                <BosDurum ikon={PartyPopper} baslik="Geciken iade yok" aciklama="Tüm araçlar zamanında dönmüş." />
              </div>
            ) : (
              <ul className="mt-4 divide-y divide-border">
                {gecikenler.veri.map((g) => (
                  <li key={g.kiralama_id} className="flex items-center gap-3 py-3">
                    <span aria-hidden="true" className="grid size-9 shrink-0 place-items-center rounded-lg bg-uyari-zemin text-uyari-metin">
                      <AlarmClock className="size-4.5" />
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-2">
                        <Plaka plaka={g.plaka} />
                        <span className="truncate text-sm font-medium">{g.marka_model}</span>
                      </div>
                      <p className="mt-0.5 truncate text-xs text-muted-foreground">
                        {g.musteri_ad_soyad} · {g.sube_adi}
                      </p>
                    </div>
                    <div className="text-right">
                      <p className="text-sm font-semibold text-uyari-metin">{g.gecikme_gun} gün</p>
                      <p className="text-xs text-muted-foreground tabular">{para(g.tahmini_ceza)}</p>
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </section>
        )}
      </div>
    </>
  );
}

/** Bir KPI'ın okuma sonucunu karta çevirir: yetki yoksa kilitli kart, hata varsa hata kutusu. */
function Kpi<T>({
  okuma,
  etiket,
  kaynak,
  children,
}: {
  okuma: Okuma<T>;
  etiket: string;
  kaynak: string;
  children: (veri: T) => React.ReactNode;
}) {
  if (okuma.durum === "yetkisiz") return <KpiYetkisiz etiket={etiket} kaynak={kaynak} />;
  if (okuma.durum === "hata") return <HataKutusu hata={okuma.hata} />;
  return <>{children(okuma.veri)}</>;
}
