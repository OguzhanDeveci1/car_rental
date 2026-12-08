"use client";

import type { ColumnDef } from "@tanstack/react-table";
import { Plaka } from "@/components/ortak/plaka";
import { VeriTablosu } from "@/components/ortak/veri-tablosu";
import { para, tarih } from "@/lib/bicim";
import type { Bakiye } from "@/lib/sorgular/raporlar";

const DURUM: Record<string, string> = { aktif: "Aktif", tamamlandi: "Tamamlandı", iptal: "İptal" };

export function BakiyeTablosu({ veri }: { veri: Bakiye[] }) {
  const kolonlar: ColumnDef<Bakiye, unknown>[] = [
    { accessorKey: "kiralama_id", header: "No", meta: { sayisal: true }, cell: ({ getValue }) => <span className="font-mono text-xs">#{String(getValue())}</span> },
    { accessorKey: "plaka", header: "Plaka", cell: ({ row }) => <Plaka plaka={row.original.plaka} /> },
    { accessorKey: "musteri_ad_soyad", header: "Müşteri", cell: ({ getValue }) => <span className="font-medium">{String(getValue())}</span> },
    { accessorKey: "sube_adi", header: "Şube", cell: ({ getValue }) => <span className="whitespace-nowrap">{String(getValue()).replace(/ Şubesi$/, "")}</span> },
    { accessorKey: "kiralama_durumu", header: "Durum", cell: ({ getValue }) => DURUM[String(getValue())] ?? String(getValue()) },
    { accessorKey: "baslangic", header: "Başlangıç", cell: ({ getValue }) => <span className="tabular whitespace-nowrap">{tarih(getValue() as string)}</span> },
    { accessorKey: "beklenen_tutar", header: "Beklenen", meta: { sayisal: true }, cell: ({ getValue }) => para(getValue() as number) },
    { accessorKey: "odenen_tutar", header: "Ödenen", meta: { sayisal: true }, cell: ({ getValue }) => para(getValue() as number) },
    {
      accessorKey: "kalan_bakiye",
      header: "Kalan",
      meta: { sayisal: true },
      cell: ({ getValue }) => <span className="font-semibold text-uyari-metin">{para(getValue() as number)}</span>,
    },
  ];
  return (
    <VeriTablosu
      veri={veri}
      kolonlar={kolonlar}
      baslik="Ödemesi eksik kiralamalar"
      aramaEtiketi="Plaka, müşteri ya da şubede ara"
      aramaYeriTutucu="Plaka, müşteri, şube…"
      baslangicSiralama={[{ id: "kalan_bakiye", desc: true }]}
      bosMesaji="Ödemesi eksik kiralama yok."
    />
  );
}
