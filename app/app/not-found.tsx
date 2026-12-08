import Link from "next/link";
import { MapPinOff } from "lucide-react";
import { Button } from "@/components/ui/button";

export default function BulunamadiSayfasi() {
  return (
    <main className="grid min-h-dvh place-items-center px-4">
      <div className="max-w-md text-center">
        <span aria-hidden="true" className="mx-auto grid size-14 place-items-center rounded-2xl bg-kiremit-pastel text-kiremit-en-koyu">
          <MapPinOff className="size-7" />
        </span>
        <h1 className="mt-5 text-3xl font-semibold">Sayfa bulunamadı</h1>
        <p className="mt-2 text-muted-foreground">Aradığınız adres bu uygulamada yok.</p>
        <Button asChild className="mt-6">
          <Link href="/panel">Gösterge paneline dön</Link>
        </Button>
      </div>
    </main>
  );
}
