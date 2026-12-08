import type { ComponentProps, ReactNode } from "react";
import { ChevronDown } from "lucide-react";
import { cn } from "@/lib/utils";

/** Etiket + alan + (varsa) hata/açıklama. Hata metni alana aria-describedby ile bağlanır. */
export function Alan({
  id,
  etiket,
  hata,
  aciklama,
  children,
  className,
}: {
  id: string;
  etiket: ReactNode;
  hata?: string;
  aciklama?: ReactNode;
  children: ReactNode;
  className?: string;
}) {
  return (
    <div className={cn("flex min-w-0 flex-col gap-1.5", className)}>
      <label htmlFor={id} className="text-sm font-medium">
        {etiket}
      </label>
      {children}
      {aciklama && !hata && (
        <p id={`${id}-aciklama`} className="text-xs text-muted-foreground">
          {aciklama}
        </p>
      )}
      {hata && (
        <p id={`${id}-hata`} role="alert" className="text-xs font-medium text-hata">
          {hata}
        </p>
      )}
    </div>
  );
}

/** Yerel <select>: klavye, ekran okuyucu ve GET formlarıyla sorunsuz çalışır. */
export function Secim({ className, children, ...props }: ComponentProps<"select">) {
  return (
    <div className="relative">
      <select
        {...props}
        className={cn(
          "h-9 w-full appearance-none rounded-lg border border-input bg-card py-1 pr-9 pl-3 text-sm text-foreground transition-colors outline-none focus-visible:border-ring focus-visible:ring-3 focus-visible:ring-ring/50 disabled:opacity-50 aria-invalid:border-destructive",
          className,
        )}
      >
        {children}
      </select>
      <ChevronDown aria-hidden="true" className="pointer-events-none absolute top-1/2 right-3 size-4 -translate-y-1/2 text-taupe" />
    </div>
  );
}
