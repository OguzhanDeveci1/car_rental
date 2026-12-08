"use client";

import { useTransition } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { Loader2, RefreshCw } from "lucide-react";
import { Button } from "@/components/ui/button";
import { raporuYenileEylemi } from "@/app/(uygulama)/raporlar/actions";

export function YenileDugmesi() {
  const [bekliyor, baslat] = useTransition();
  const router = useRouter();
  return (
    <Button
      variant="outline"
      size="lg"
      className="gap-1.5"
      disabled={bekliyor}
      onClick={() =>
        baslat(async () => {
          const s = await raporuYenileEylemi();
          if (s.ok) {
            toast.success("Rapor yenilendi", { description: `REFRESH MATERIALIZED VIEW CONCURRENTLY · ${s.veri} ms` });
            router.refresh();
          } else toast.error(s.hata.baslik, { description: s.hata.mesaj });
        })
      }
    >
      {bekliyor ? <Loader2 aria-hidden="true" className="animate-spin" /> : <RefreshCw aria-hidden="true" />}
      {bekliyor ? "Yenileniyor…" : "Raporu yenile"}
    </Button>
  );
}
