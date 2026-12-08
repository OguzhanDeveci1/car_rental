"use client";

import { useState } from "react";
import type { ColumnDef } from "@tanstack/react-table";
import { Ban, PackageCheck } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Plaka } from "@/components/ortak/plaka";
import { VeriTablosu } from "@/components/ortak/veri-tablosu";
import { gunFarkiMetni, para, tarih } from "@/lib/bicim";
import type { AktifKiralama } from "@/lib/sorgular/kiralama";
import { cn } from "@/lib/utils";
import { IadePenceresi } from "./iade-penceresi";
import { IptalPenceresi } from "./iptal-penceresi";

function KalanGun({ gun, basladi }: { gun: number; basladi: boolean }) {
  if (!basladi) return <span className="rounded-full bg-bilgi-zemin px-2 py-0.5 text-xs font-semibold text-bilgi-metin">Başlamadı</span>;
  return (
    <span
      className={cn(
        "rounded-full px-2 py-0.5 text-xs font-semibold whitespace-nowrap",
        gun < 0 ? "bg-uyari text-[#2b1d15]" : gun <= 1 ? "bg-uyari-zemin text-uyari-metin" : "bg-basari-zemin text-basari-metin",
      )}
    >
      {gunFarkiMetni(gun)}
    </span>
  );
}

export function AktifKiralamalarTablosu({ veri, bugun, islemYapabilir }: { veri: AktifKiralama[]; bugun: string; islemYapabilir: boolean }) {
  const [iade, setIade] = useState<number | null>(null);
  const [iptal, setIptal] = useState<AktifKiralama | null>(null);

  const kolonlar: ColumnDef<AktifKiralama, unknown>[] = [
    { accessorKey: "kiralama_id", header: "No", meta: { sayisal: true }, cell: ({ getValue }) => <span className="font-mono text-xs">#{String(getValue())}</span> },
    { accessorKey: "plaka", header: "Plaka", cell: ({ row }) => <Plaka plaka={row.original.plaka} /> },
    { accessorKey: "marka_model", header: "Araç", cell: ({ getValue }) => <span className="font-medium">{String(getValue())}</span> },
    {
      accessorKey: "musteri_ad_soyad",
      header: "Müşteri",
      cell: ({ row }) => (
        <span className="block min-w-36">
          <span className="block font-medium">{row.original.musteri_ad_soyad}</span>
          <span className="block font-mono text-xs text-muted-foreground" translate="no">
            {row.original.musteri_telefon_maskeli}
          </span>
        </span>
      ),
    },
    { accessorKey: "sube_adi", header: "Şube", cell: ({ getValue }) => <span className="whitespace-nowrap">{String(getValue()).replace(/ Şubesi$/, "")}</span> },
    { accessorKey: "baslangic", header: "Başlangıç", cell: ({ getValue }) => <span className="tabular whitespace-nowrap">{tarih(getValue() as string)}</span> },
    { accessorKey: "bitis", header: "Bitiş", cell: ({ getValue }) => <span className="tabular whitespace-nowrap">{tarih(getValue() as string)}</span> },
    {
      accessorKey: "kalan_gun",
      header: "Kalan",
      cell: ({ row }) => <KalanGun gun={row.original.kalan_gun} basladi={row.original.baslangic <= bugun} />,
    },
    { accessorKey: "toplam_ucret", header: "Tutar", meta: { sayisal: true }, cell: ({ getValue }) => para(getValue() as number) },
    ...(islemYapabilir
      ? ([
          {
            id: "eylem",
            header: () => <span className="sr-only">İşlemler</span>,
            enableSorting: false,
            cell: ({ row }) => {
              const k = row.original;
              const basladi = k.baslangic <= bugun;
              return (
                <div className="flex justify-end gap-1.5">
                  {basladi ? (
                    <Button size="sm" onClick={() => setIade(k.kiralama_id)} className="gap-1" aria-label={`${k.plaka} için iade al (kiralama ${k.kiralama_id})`}>
                      <PackageCheck aria-hidden="true" />
                      İade al
                    </Button>
                  ) : (
                    <Button
                      size="sm"
                      variant="destructive"
                      onClick={() => setIptal(k)}
                      className="gap-1"
                      aria-label={`Kiralama ${k.kiralama_id} (${k.plaka}) iptal et`}
                    >
                      <Ban aria-hidden="true" />
                      İptal et
                    </Button>
                  )}
                </div>
              );
            },
          },
        ] satisfies ColumnDef<AktifKiralama, unknown>[])
      : []),
  ];

  return (
    <>
      <VeriTablosu
        veri={veri}
        kolonlar={kolonlar}
        baslik="Aktif kiralamalar"
        aramaEtiketi="Plaka, araç ya da müşteride ara"
        aramaYeriTutucu="Plaka, araç, müşteri…"
        satirSinifi={(s) => (s.original.kalan_gun < 0 ? "bg-uyari-zemin/70 hover:bg-uyari-zemin" : undefined)}
        bosMesaji="Şu anda devam eden kiralama yok."
        aracCubugu={
          <p className="flex items-center gap-2 text-xs text-muted-foreground">
            <span aria-hidden="true" className="size-3 rounded-sm bg-uyari-zemin ring-1 ring-uyari/50" />
            Gecikmiş (kalan gün negatif)
          </p>
        }
      />
      {iade !== null && <IadePenceresi kiralamaId={iade} acik kapat={() => setIade(null)} />}
      {iptal && <IptalPenceresi kiralama={iptal} acik kapat={() => setIptal(null)} />}
    </>
  );
}
