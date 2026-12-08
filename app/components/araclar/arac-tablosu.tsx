"use client";

import Link from "next/link";
import type { ColumnDef } from "@tanstack/react-table";
import { Button } from "@/components/ui/button";
import { Plaka } from "@/components/ortak/plaka";
import { SegmentRozeti } from "@/components/ortak/segment-rozeti";
import { VeriTablosu } from "@/components/ortak/veri-tablosu";
import { para, sayi } from "@/lib/bicim";
import type { MusaitArac } from "@/lib/sorgular/araclar";
import { aracKiralaLinki } from "./arac-karti";

export function AracTablosu({ araclar, baslangic, bitis }: { araclar: MusaitArac[]; baslangic?: string; bitis?: string }) {
  const tarihli = Boolean(baslangic && bitis);
  const kolonlar: ColumnDef<MusaitArac, unknown>[] = [
    { accessorKey: "plaka", header: "Plaka", cell: ({ row }) => <Plaka plaka={row.original.plaka} /> },
    {
      id: "arac",
      accessorFn: (a) => `${a.marka} ${a.model}`,
      header: "Araç",
      cell: ({ row }) => (
        <span className="font-medium">
          {row.original.marka} {row.original.model} <span className="text-muted-foreground">· {row.original.model_yili}</span>
        </span>
      ),
    },
    { accessorKey: "segment", header: "Segment", cell: ({ row }) => <SegmentRozeti segment={row.original.segment} /> },
    { accessorKey: "yakit_tipi", header: "Yakıt", cell: ({ getValue }) => <span className="capitalize">{String(getValue())}</span> },
    { accessorKey: "vites", header: "Vites", cell: ({ getValue }) => <span className="capitalize">{String(getValue())}</span> },
    { accessorKey: "sube_adi", header: "Şube" },
    { accessorKey: "km", header: "Km", meta: { sayisal: true }, cell: ({ getValue }) => sayi(getValue() as number) },
    { accessorKey: "gunluk_ucret", header: "Günlük", meta: { sayisal: true }, cell: ({ getValue }) => para(getValue() as number) },
    ...(tarihli
      ? ([
          {
            accessorKey: "toplam_ucret",
            header: "Toplam",
            meta: { sayisal: true },
            cell: ({ row }) =>
              row.original.tarihte_musait === false ? (
                <span className="font-medium text-hata">Dolu</span>
              ) : (
                <span>
                  {para(row.original.toplam_ucret)}
                  {(row.original.indirim_orani ?? 0) > 0 && (
                    <span className="ml-1.5 rounded-full bg-basari-zemin px-1.5 py-0.5 text-[0.7rem] font-semibold text-basari-metin">
                      %{Math.round((row.original.indirim_orani ?? 0) * 100)}
                    </span>
                  )}
                </span>
              ),
          },
        ] satisfies ColumnDef<MusaitArac, unknown>[])
      : []),
    {
      id: "eylem",
      header: () => <span className="sr-only">İşlem</span>,
      enableSorting: false,
      cell: ({ row }) =>
        row.original.tarihte_musait === false ? null : (
          <Button asChild size="sm" variant="outline">
            <Link href={aracKiralaLinki(row.original, baslangic, bitis)} aria-label={`${row.original.plaka} plakalı aracı kirala`}>
              Kirala
            </Link>
          </Button>
        ),
    },
  ];
  return (
    <VeriTablosu
      veri={araclar}
      kolonlar={kolonlar}
      baslik="Müsait araçlar"
      aramaEtiketi="Plaka, marka ya da modelde ara"
      aramaYeriTutucu="Plaka, marka, model…"
      sayfaBoyutu={20}
    />
  );
}
