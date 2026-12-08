"use client";

import { useEffect } from "react";
import Link from "next/link";
import { RotateCcw, TriangleAlert } from "lucide-react";
import { Button } from "@/components/ui/button";

// Beklenmeyen hatalar için. (Veritabanı yetki reddi ve iş kuralı hataları
// sayfalarda ayrıca yakalanır ve kendi ekranlarıyla gösterilir.)
export default function HataSinirlari({ error, reset }: { error: Error & { digest?: string }; reset: () => void }) {
  useEffect(() => {
    console.error(error);
  }, [error]);

  return (
    <section role="alert" className="mx-auto mt-6 max-w-xl rounded-2xl border border-border bg-card p-8 shadow-sicak">
      <span aria-hidden="true" className="grid size-12 place-items-center rounded-2xl bg-hata-zemin text-hata">
        <TriangleAlert className="size-6" />
      </span>
      <h1 className="mt-4 text-2xl font-semibold">Sayfa yüklenemedi</h1>
      <p className="mt-2 text-muted-foreground">
        Beklenmeyen bir hata oluştu. Veritabanının çalıştığını kontrol edip tekrar deneyin.
      </p>
      {error.digest && (
        <p className="mt-2 font-mono text-xs text-muted-foreground" translate="no">
          Hata kodu: {error.digest}
        </p>
      )}
      <div className="mt-6 flex flex-wrap gap-2">
        <Button onClick={reset} className="gap-2">
          <RotateCcw aria-hidden="true" />
          Tekrar dene
        </Button>
        <Button asChild variant="outline">
          <Link href="/panel">Gösterge paneline dön</Link>
        </Button>
      </div>
    </section>
  );
}
