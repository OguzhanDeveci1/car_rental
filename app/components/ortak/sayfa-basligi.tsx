import type { ReactNode } from "react";
import { Database } from "lucide-react";

/**
 * Sayfa başlığı. `nesneler`: bu sayfanın kullandığı veritabanı nesneleri
 * (view, fonksiyon, procedure); hocanın neyin çalıştığını görebilmesi için.
 */
export function SayfaBasligi({
  baslik,
  aciklama,
  nesneler,
  eylem,
}: {
  baslik: string;
  aciklama?: ReactNode;
  nesneler?: string[];
  eylem?: ReactNode;
}) {
  return (
    <div className="mb-6 flex flex-col gap-4 sm:mb-8 md:flex-row md:items-end md:justify-between">
      <div className="min-w-0">
        <h1 className="text-3xl font-semibold tracking-tight text-foreground sm:text-[2.1rem]">{baslik}</h1>
        {aciklama && <p className="mt-1.5 max-w-2xl text-[0.95rem] text-muted-foreground">{aciklama}</p>}
        {nesneler && nesneler.length > 0 && (
          <ul aria-label="Kullanılan veritabanı nesneleri" className="mt-3 flex flex-wrap items-center gap-1.5">
            <li aria-hidden="true">
              <Database className="size-3.5 text-taupe" />
            </li>
            {nesneler.map((n) => (
              <li key={n}>
                <code translate="no" className="rounded-md border border-border bg-card px-1.5 py-0.5 font-mono text-[0.7rem] text-kiremit-metin">
                  {n}
                </code>
              </li>
            ))}
          </ul>
        )}
      </div>
      {eylem && <div className="flex shrink-0 flex-wrap gap-2">{eylem}</div>}
    </div>
  );
}
