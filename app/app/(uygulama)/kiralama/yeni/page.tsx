import type { Metadata } from "next";
import { CarFront } from "lucide-react";
import Link from "next/link";
import { Button } from "@/components/ui/button";
import { BosDurum } from "@/components/ortak/bos-durum";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { YetkiYok } from "@/components/ortak/yetki-yok";
import { KiralamaSihirbazi } from "@/components/kiralama/sihirbaz";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { bugunISO, gunEkle } from "@/lib/bicim";
import { aracSecenekleri } from "@/lib/sorgular/araclar";
import { rolIleOku } from "@/lib/sorgular/oku";

export const metadata: Metadata = { title: "Yeni kiralama" };

const tarihMi = (v: unknown): v is string => typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v);

export default async function YeniKiralamaSayfasi({ searchParams }: PageProps<"/kiralama/yeni">) {
  const oturum = await oturumuZorunluKil();
  const p = await searchParams;
  const okuma = await rolIleOku(oturum.kullanici, aracSecenekleri);
  if (okuma.durum === "yetkisiz") return <YetkiYok hata={okuma.hata} kullanici={oturum.kullanici} />;

  const bugun = bugunISO();
  const aracId = Number(p.arac);
  const baslangic = tarihMi(p.baslangic) && p.baslangic >= bugun ? p.baslangic : bugun;
  const bitis = tarihMi(p.bitis) && p.bitis > baslangic ? p.bitis : gunEkle(baslangic, 3);
  const gorunmeyenArac = okuma.durum === "tamam" && Number.isInteger(aracId) && aracId > 0 && !okuma.veri.some((a) => a.arac_id === aracId);

  return (
    <>
      <SayfaBasligi
        baslik="Yeni kiralama"
        aciklama="Araç ve tarihleri seçin, müşteriyi bulun ya da yeni kaydedin, özeti onaylayın. Kayıt sp_kiralama_olustur procedure'ü ile oluşturulur; kurallar veritabanında denetlenir."
        nesneler={["v_musait_araclar", "fn_arac_musait_mi", "fn_kiralama_ucreti", "v_musteri_maskeli", "sp_musteri_ekle", "sp_kiralama_olustur"]}
      />
      {gorunmeyenArac && (
        <HataKutusu
          className="mb-6"
          hata={{
            tur: "yetki",
            baslik: `Araç #${aracId} listenizde yok`,
            mesaj: "Bu araç bugün müsait değil ya da başka bir şubeye ait. Şube personeli yalnızca kendi şubesinin araçlarını görür (RLS: pol_arac_sube_personeli).",
          }}
        />
      )}
      {okuma.durum === "hata" ? (
        <HataKutusu hata={okuma.hata} />
      ) : okuma.veri.length === 0 ? (
        <BosDurum
          ikon={CarFront}
          baslik="Şu anda müsait araç yok"
          aciklama="Tüm araçlar kirada, bakımda ya da pasif. Bir iade alındığında araç yeniden listelenir."
          eylem={
            <Button asChild variant="outline">
              <Link href="/kiralamalar">Aktif kiralamalara git</Link>
            </Button>
          }
        />
      ) : (
        <KiralamaSihirbazi
          araclar={okuma.veri}
          personel={oturum.personel ? `${oturum.personel.ad} ${oturum.personel.soyad} · ${oturum.personel.sube_adi}` : oturum.kullanici}
          bugun={bugun}
          baslangicDegerleri={{
            aracId: okuma.veri.some((a) => a.arac_id === aracId) ? aracId : undefined,
            baslangic,
            bitis,
          }}
        />
      )}
    </>
  );
}
