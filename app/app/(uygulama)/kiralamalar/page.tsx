import type { Metadata } from "next";
import Link from "next/link";
import { Button } from "@/components/ui/button";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { YetkiYok } from "@/components/ortak/yetki-yok";
import { AktifKiralamalarTablosu } from "@/components/kiralama/aktif-kiralamalar-tablosu";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { bugunISO, sayi } from "@/lib/bicim";
import { aktifKiralamalar } from "@/lib/sorgular/kiralama";
import { rolIleOku } from "@/lib/sorgular/oku";

export const metadata: Metadata = { title: "Aktif kiralamalar" };

export default async function KiralamalarSayfasi() {
  const oturum = await oturumuZorunluKil();
  const okuma = await rolIleOku(oturum.kullanici, aktifKiralamalar);
  if (okuma.durum === "yetkisiz") return <YetkiYok hata={okuma.hata} kullanici={oturum.kullanici} />;

  const geciken = okuma.durum === "tamam" ? okuma.veri.filter((k) => k.gecikmis).length : 0;
  return (
    <>
      <SayfaBasligi
        baslik="Aktif kiralamalar"
        aciklama={
          okuma.durum === "tamam"
            ? `${sayi(okuma.veri.length)} devam eden kiralama${geciken ? `, ${sayi(geciken)} tanesi gecikmiş` : ""}. İade ve iptal procedure'lerle yapılır.`
            : undefined
        }
        nesneler={["v_aktif_kiralamalar", "fn_gecikme_cezasi", "sp_arac_iade", "sp_kiralama_iptal"]}
        eylem={
          <Button asChild size="lg">
            <Link href="/kiralama/yeni">Yeni kiralama</Link>
          </Button>
        }
      />
      {okuma.durum === "hata" ? (
        <HataKutusu hata={okuma.hata} />
      ) : (
        <AktifKiralamalarTablosu veri={okuma.veri} bugun={bugunISO()} islemYapabilir={oturum.rol !== "muhasebe"} />
      )}
    </>
  );
}
