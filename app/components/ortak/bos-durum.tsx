import type { ReactNode } from "react";
import type { LucideIcon } from "lucide-react";

/** Boş liste durumu: neden boş olduğunu ve ne yapılabileceğini söyler. */
export function BosDurum({
  ikon: Ikon,
  baslik,
  aciklama,
  eylem,
}: {
  ikon: LucideIcon;
  baslik: string;
  aciklama: ReactNode;
  eylem?: ReactNode;
}) {
  return (
    <div className="flex flex-col items-center rounded-xl border border-dashed border-kum bg-card/60 px-6 py-12 text-center">
      <span aria-hidden="true" className="grid size-12 place-items-center rounded-2xl bg-muted text-taupe">
        <Ikon className="size-6" />
      </span>
      <p className="mt-4 font-heading text-lg font-semibold">{baslik}</p>
      <p className="mt-1 max-w-md text-sm text-muted-foreground">{aciklama}</p>
      {eylem && <div className="mt-5">{eylem}</div>}
    </div>
  );
}
