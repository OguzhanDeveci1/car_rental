import type { Metadata } from "next";
import { LayoutDashboard } from "lucide-react";
import { BosDurum } from "@/components/ortak/bos-durum";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { oturumuZorunluKil } from "@/lib/auth/oturum";

export const metadata: Metadata = { title: "Gösterge paneli" };

export default async function PanelSayfasi() {
  const oturum = await oturumuZorunluKil();
  return (
    <>
      <SayfaBasligi
        baslik={`Merhaba, ${oturum.personel?.ad ?? oturum.kullanici}`}
        aciklama="Gösterge paneli bir sonraki aşamada doldurulacak."
      />
      <BosDurum ikon={LayoutDashboard} baslik="Henüz içerik yok" aciklama="KPI kartları ve gelir grafiği B aşamasında eklenecek." />
    </>
  );
}
