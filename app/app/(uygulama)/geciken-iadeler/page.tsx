import type { Metadata } from "next";
import { AlarmClock, PartyPopper, Wallet } from "lucide-react";
import { BosDurum } from "@/components/ortak/bos-durum";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { KpiKarti } from "@/components/ortak/kpi-karti";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { YetkiYok } from "@/components/ortak/yetki-yok";
import { GecikenTablosu } from "@/components/takip/geciken-tablosu";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { kisaPara, para, sayi } from "@/lib/bicim";
import { rolIleOku } from "@/lib/sorgular/oku";
import { gecikenIadeler } from "@/lib/sorgular/takip";

export const metadata: Metadata = { title: "Geciken iadeler" };

export default async function GecikenIadelerSayfasi() {
  const oturum = await oturumuZorunluKil();
  const okuma = await rolIleOku(oturum.kullanici, gecikenIadeler);
  if (okuma.durum === "yetkisiz") return <YetkiYok hata={okuma.hata} kullanici={oturum.kullanici} />;

  return (
    <>
      <SayfaBasligi
        baslik="Geciken iadeler"
        aciklama="Bitiş tarihi geçtiği hâlde iadesi alınmamış kiralamalar. Tahmini ceza, bugün iade alınırsa uygulanacak tutardır (Kural 6: geciken her gün için günlük ücretin %150'si)."
        nesneler={["v_geciken_iadeler", "fn_gecikme_cezasi", "sp_arac_iade"]}
      />
      {okuma.durum === "hata" ? (
        <HataKutusu hata={okuma.hata} />
      ) : okuma.veri.length === 0 ? (
        <BosDurum ikon={PartyPopper} baslik="Geciken iade yok" aciklama="Tüm araçlar zamanında dönmüş." />
      ) : (
        <>
          <section aria-label="Özet" className="mb-6 grid gap-4 sm:grid-cols-3">
            <KpiKarti etiket="Geciken kiralama" deger={sayi(okuma.veri.length)} ikon={AlarmClock} vurgu="uyari" kaynak="v_geciken_iadeler" />
            <KpiKarti
              etiket="En uzun gecikme"
              deger={`${okuma.veri[0].gecikme_gun} gün`}
              aciklama={`${okuma.veri[0].plaka} · ${okuma.veri[0].musteri_ad_soyad}`}
              ikon={AlarmClock}
              vurgu="hata"
              kaynak="v_geciken_iadeler"
            />
            {(() => {
              const toplam = okuma.veri.reduce((a, g) => a + g.tahmini_ceza, 0);
              return <KpiKarti etiket="Toplam tahmini ceza" deger={kisaPara(toplam)} aciklama={para(toplam)} ikon={Wallet} kaynak="fn_gecikme_cezasi" />;
            })()}
          </section>
          <GecikenTablosu veri={okuma.veri} islemYapabilir={oturum.rol !== "muhasebe"} />
        </>
      )}
    </>
  );
}
