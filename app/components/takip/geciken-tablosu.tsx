"use client";

import { useState } from "react";
import type { ColumnDef } from "@tanstack/react-table";
import { PackageCheck } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Plaka } from "@/components/ortak/plaka";
import { VeriTablosu } from "@/components/ortak/veri-tablosu";
import { IadePenceresi } from "@/components/kiralama/iade-penceresi";
import { para, tarih } from "@/lib/bicim";
import type { GecikenIade } from "@/lib/sorgular/takip";

export function GecikenTablosu({ veri, islemYapabilir }: { veri: GecikenIade[]; islemYapabilir: boolean }) {
  const [iade, setIade] = useState<number | null>(null);
  const kolonlar: ColumnDef<GecikenIade, unknown>[] = [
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
    { accessorKey: "bitis", header: "Bitiş", cell: ({ getValue }) => <span className="tabular whitespace-nowrap">{tarih(getValue() as string)}</span> },
    {
      accessorKey: "gecikme_gun",
      header: "Gecikme",
      meta: { sayisal: true },
      cell: ({ getValue }) => (
        <span className="rounded-full bg-uyari px-2 py-0.5 text-xs font-semibold whitespace-nowrap text-[#2b1d15]">{String(getValue())} gün</span>
      ),
    },
    { accessorKey: "gunluk_ucret", header: "Günlük", meta: { sayisal: true }, cell: ({ getValue }) => para(getValue() as number) },
    {
      accessorKey: "tahmini_ceza",
      header: "Tahmini ceza",
      meta: { sayisal: true },
      cell: ({ getValue }) => <span className="font-semibold text-uyari-metin">{para(getValue() as number)}</span>,
    },
    ...(islemYapabilir
      ? ([
          {
            id: "eylem",
            header: () => <span className="sr-only">İşlem</span>,
            enableSorting: false,
            cell: ({ row }) => (
              <div className="flex justify-end">
                <Button size="sm" className="gap-1" onClick={() => setIade(row.original.kiralama_id)} aria-label={`${row.original.plaka} için iade al`}>
                  <PackageCheck aria-hidden="true" />
                  İade al
                </Button>
              </div>
            ),
          },
        ] satisfies ColumnDef<GecikenIade, unknown>[])
      : []),
  ];
  return (
    <>
      <VeriTablosu
        veri={veri}
        kolonlar={kolonlar}
        baslik="Geciken iadeler, gecikme gününe göre"
        aramaEtiketi="Plaka, araç ya da müşteride ara"
        aramaYeriTutucu="Plaka, araç, müşteri…"
        baslangicSiralama={[{ id: "gecikme_gun", desc: true }]}
        bosMesaji="Geciken iade yok."
      />
      {iade !== null && <IadePenceresi kiralamaId={iade} acik kapat={() => setIade(null)} />}
    </>
  );
}
