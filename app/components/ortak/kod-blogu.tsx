import { cn } from "@/lib/utils";

/** SQL ya da veritabanı hata çıktısını gösteren kod bloğu. */
export function KodBlogu({
  children,
  baslik,
  tur = "sql",
  className,
}: {
  children: string;
  baslik?: string;
  tur?: "sql" | "hata" | "cikti";
  className?: string;
}) {
  const stil = {
    sql: "border-kiremit-en-koyu/20 bg-[#2b1d15] text-[#f6efe6]",
    hata: "border-hata/30 bg-hata-zemin text-hata",
    cikti: "border-border bg-muted text-foreground",
  }[tur];
  return (
    <figure className={cn("min-w-0 overflow-hidden rounded-xl border", stil, className)}>
      {baslik && (
        <figcaption
          className={cn(
            "border-b px-3 py-1.5 font-sans text-[0.7rem] font-semibold tracking-wide uppercase",
            tur === "sql" ? "border-white/10 text-kiremit-pastel" : "border-current/15 opacity-90",
          )}
        >
          {baslik}
        </figcaption>
      )}
      <pre className="overflow-x-auto p-3 font-mono text-[0.78rem] leading-relaxed whitespace-pre-wrap" translate="no">
        <code>{children}</code>
      </pre>
    </figure>
  );
}
