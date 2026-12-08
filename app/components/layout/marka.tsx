import Link from "next/link";
import { KeyRound } from "lucide-react";

/** Uygulama logosu: kiremit zemin üzerinde anahtar. */
export function Marka({ acikZemin = false }: { acikZemin?: boolean }) {
  return (
    <Link href="/panel" className="flex items-center gap-2.5 rounded-lg" aria-label="Araç Kiralama — gösterge paneline git">
      <span
        aria-hidden="true"
        className={
          acikZemin
            ? "grid size-9 place-items-center rounded-xl bg-kiremit text-bej-acik shadow-sicak-sm"
            : "grid size-9 place-items-center rounded-xl bg-bej text-kiremit-en-koyu"
        }
      >
        <KeyRound className="size-4.5 -rotate-45" />
      </span>
      <span className="leading-tight">
        <span className={`block font-heading text-lg font-semibold ${acikZemin ? "text-foreground" : "text-sidebar-foreground"}`}>
          Araç Kiralama
        </span>
        <span className={`block text-[0.7rem] tracking-wide ${acikZemin ? "text-muted-foreground" : "text-kiremit-pastel"}`}>
          Şube yönetim paneli
        </span>
      </span>
    </Link>
  );
}
