import { Skeleton } from "@/components/ui/skeleton";

// Sayfa verisi gelirken gösterilen iskelet (düzen kaymasını önlemek için
// başlık + KPI + tablo alanlarını taklit eder).
export default function Yukleniyor() {
  return (
    <div role="status" aria-busy="true" aria-label="Sayfa yükleniyor…">
      <Skeleton className="h-9 w-64 bg-muted" />
      <Skeleton className="mt-3 h-4 w-96 max-w-full bg-muted" />
      <div className="mt-8 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        {Array.from({ length: 4 }, (_, i) => (
          <Skeleton key={i} className="h-28 rounded-xl bg-muted" />
        ))}
      </div>
      <Skeleton className="mt-6 h-80 rounded-xl bg-muted" />
      <span className="sr-only">Yükleniyor…</span>
    </div>
  );
}
