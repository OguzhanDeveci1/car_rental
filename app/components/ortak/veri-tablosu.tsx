"use client";

import { useState, type ReactNode } from "react";
import {
  flexRender,
  getCoreRowModel,
  getFilteredRowModel,
  getPaginationRowModel,
  getSortedRowModel,
  useReactTable,
  type ColumnDef,
  type Row,
  type SortingState,
} from "@tanstack/react-table";
import { ArrowDown, ArrowUp, ArrowUpDown, ChevronLeft, ChevronRight, Search, SearchX } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { sayi } from "@/lib/bicim";
import { cn } from "@/lib/utils";

declare module "@tanstack/react-table" {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  interface ColumnMeta<TData, TValue> {
    /** Sayı kolonları sağa yaslanır ve tabular rakam kullanır */
    sayisal?: boolean;
    /** Başlık hücresine ek sınıf */
    baslikSinifi?: string;
  }
}

/**
 * TanStack Table ile sıralanabilir, aranabilir, sayfalı tablo.
 * - Sıralama başlıktaki düğmeyle (klavyeyle de) yapılır; aria-sort güncellenir.
 * - Arama tüm kolonlarda çalışır (Türkçe büyük/küçük harf duyarsız).
 * - Boş sonuç için açıklamalı boş durum gösterilir.
 */
export function VeriTablosu<T>({
  veri,
  kolonlar,
  aramaEtiketi = "Tabloda ara",
  aramaYeriTutucu = "Ara…",
  satirSinifi,
  sayfaBoyutu = 15,
  baslangicSiralama = [],
  bosMesaji,
  aracCubugu,
  baslik,
}: {
  veri: T[];
  kolonlar: ColumnDef<T, unknown>[];
  aramaEtiketi?: string;
  aramaYeriTutucu?: string;
  satirSinifi?: (satir: Row<T>) => string | undefined;
  sayfaBoyutu?: number;
  baslangicSiralama?: SortingState;
  bosMesaji?: ReactNode;
  /** Aramanın yanında gösterilecek ek kontroller */
  aracCubugu?: ReactNode;
  /** Tablonun erişilebilir adı (caption) */
  baslik: string;
}) {
  // TanStack Table, React Compiler ile memolanamayan fonksiyonlar döndürür;
  // bu bileşen derleyicinin dışında bırakılır (bayat arayüz riskine karşı).
  "use no memo";
  const [siralama, setSiralama] = useState<SortingState>(baslangicSiralama);
  const [arama, setArama] = useState("");

  // Bilinen uyumsuzluk: bileşen yukarıdaki "use no memo" ile derleyici dışında.
  // eslint-disable-next-line react-hooks/incompatible-library
  const tablo = useReactTable({
    data: veri,
    columns: kolonlar,
    state: { sorting: siralama, globalFilter: arama },
    onSortingChange: setSiralama,
    onGlobalFilterChange: setArama,
    globalFilterFn: (satir, kolonId, deger: string) => {
      const hucre = satir.getValue(kolonId);
      if (hucre == null) return false;
      return String(hucre).toLocaleLowerCase("tr").includes(deger.toLocaleLowerCase("tr").trim());
    },
    getCoreRowModel: getCoreRowModel(),
    getSortedRowModel: getSortedRowModel(),
    getFilteredRowModel: getFilteredRowModel(),
    getPaginationRowModel: getPaginationRowModel(),
    initialState: { pagination: { pageSize: sayfaBoyutu } },
  });

  const satirlar = tablo.getRowModel().rows;
  const toplam = tablo.getFilteredRowModel().rows.length;
  const { pageIndex, pageSize } = tablo.getState().pagination;
  const ilk = toplam === 0 ? 0 : pageIndex * pageSize + 1;
  const son = Math.min(toplam, (pageIndex + 1) * pageSize);

  return (
    <div className="rounded-xl border border-border bg-card shadow-sicak">
      <div className="flex flex-col gap-3 border-b border-border p-3 sm:flex-row sm:items-center">
        <form role="search" onSubmit={(e) => e.preventDefault()} className="relative w-full sm:max-w-xs">
          <label htmlFor="tablo-arama" className="sr-only">
            {aramaEtiketi}
          </label>
          <Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-taupe" />
          <Input
            id="tablo-arama"
            type="search"
            value={arama}
            onChange={(e) => {
              setArama(e.target.value);
              tablo.setPageIndex(0);
            }}
            placeholder={aramaYeriTutucu}
            autoComplete="off"
            spellCheck={false}
            className="pl-9"
          />
        </form>
        {aracCubugu && <div className="flex flex-wrap items-center gap-2 sm:ml-auto">{aracCubugu}</div>}
      </div>

      {/* relative: hücrelerdeki sr-only (absolute) öğeler bu kapta kırpılsın, sayfayı yatay taşırmasın */}
      <div className="relative overflow-x-auto">
        <table className="w-full min-w-[720px] border-collapse text-sm">
          <caption className="sr-only">
            {baslik} — {sayi(toplam)} kayıt
          </caption>
          <thead>
            {tablo.getHeaderGroups().map((grup) => (
              <tr key={grup.id} className="border-b border-border bg-muted/50">
                {grup.headers.map((h) => {
                  const yon = h.column.getIsSorted();
                  const sayisal = h.column.columnDef.meta?.sayisal;
                  return (
                    <th
                      key={h.id}
                      scope="col"
                      aria-sort={yon === "asc" ? "ascending" : yon === "desc" ? "descending" : undefined}
                      className={cn(
                        "h-10 px-3 text-left text-xs font-semibold tracking-wide whitespace-nowrap text-muted-foreground",
                        sayisal && "text-right",
                        h.column.columnDef.meta?.baslikSinifi,
                      )}
                    >
                      {h.isPlaceholder ? null : h.column.getCanSort() ? (
                        <button
                          type="button"
                          onClick={h.column.getToggleSortingHandler()}
                          className={cn(
                            "inline-flex min-h-8 items-center gap-1 rounded-md px-1 -mx-1 hover:text-foreground",
                            sayisal && "flex-row-reverse",
                          )}
                        >
                          {flexRender(h.column.columnDef.header, h.getContext())}
                          {yon === "asc" ? (
                            <ArrowUp aria-hidden="true" className="size-3.5 text-kiremit" />
                          ) : yon === "desc" ? (
                            <ArrowDown aria-hidden="true" className="size-3.5 text-kiremit" />
                          ) : (
                            <ArrowUpDown aria-hidden="true" className="size-3.5 opacity-50" />
                          )}
                        </button>
                      ) : (
                        flexRender(h.column.columnDef.header, h.getContext())
                      )}
                    </th>
                  );
                })}
              </tr>
            ))}
          </thead>
          <tbody>
            {satirlar.map((satir) => (
              <tr
                key={satir.id}
                className={cn("border-b border-border/70 transition-colors last:border-0 hover:bg-muted/40", satirSinifi?.(satir))}
              >
                {satir.getVisibleCells().map((hucre) => (
                  <td
                    key={hucre.id}
                    className={cn("px-3 py-2.5 align-middle", hucre.column.columnDef.meta?.sayisal && "text-right tabular whitespace-nowrap")}
                  >
                    {flexRender(hucre.column.columnDef.cell, hucre.getContext())}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
        {satirlar.length === 0 && (
          <div className="flex flex-col items-center px-6 py-12 text-center" role="status">
            <SearchX aria-hidden="true" className="size-8 text-taupe" />
            <p className="mt-3 font-medium">{arama ? `"${arama}" ile eşleşen kayıt yok.` : "Gösterilecek kayıt yok."}</p>
            <div className="mt-1 max-w-md text-sm text-muted-foreground">
              {arama ? (
                <button type="button" onClick={() => setArama("")} className="font-medium text-kiremit-metin underline underline-offset-4">
                  Aramayı temizle
                </button>
              ) : (
                bosMesaji
              )}
            </div>
          </div>
        )}
      </div>

      {toplam > 0 && (
        <div className="flex flex-col items-center justify-between gap-2 border-t border-border px-3 py-2.5 text-sm sm:flex-row">
          <p className="text-muted-foreground tabular" aria-live="polite">
            {sayi(ilk)}–{sayi(son)} / {sayi(toplam)} kayıt
          </p>
          <div className="flex items-center gap-1">
            <Button
              variant="outline"
              size="sm"
              onClick={() => tablo.previousPage()}
              disabled={!tablo.getCanPreviousPage()}
              aria-label="Önceki sayfa"
            >
              <ChevronLeft aria-hidden="true" />
            </Button>
            <span className="px-2 text-muted-foreground tabular">
              {pageIndex + 1} / {Math.max(tablo.getPageCount(), 1)}
            </span>
            <Button variant="outline" size="sm" onClick={() => tablo.nextPage()} disabled={!tablo.getCanNextPage()} aria-label="Sonraki sayfa">
              <ChevronRight aria-hidden="true" />
            </Button>
          </div>
        </div>
      )}
    </div>
  );
}
