import { ayAdi, para, sayi } from "@/lib/bicim";
import type { GelirNoktasi, SubeSerisi } from "./gelir-verisi";

/** Lejant: renk örneği + metin (metin hiçbir zaman seri renginde değildir). */
export function Lejant({ seriler, sekil = "cizgi" }: { seriler: SubeSerisi[]; sekil?: "cizgi" | "kare" }) {
  return (
    <ul aria-label="Şubeler" className="flex flex-wrap gap-x-4 gap-y-1.5 text-sm">
      {seriler.map((s) => (
        <li key={s.id} className="flex items-center gap-1.5">
          <span
            aria-hidden="true"
            className={sekil === "cizgi" ? "h-0.5 w-4 rounded-full" : "size-2.5 rounded-[3px]"}
            style={{ background: s.renk }}
          />
          <span className="text-foreground">{s.kisaAd}</span>
        </li>
      ))}
    </ul>
  );
}

/** Grafiğin tablo görünümü (renk görmeyen ve ekran okuyucu kullanıcılar için). */
export function GelirTablosu({ veri, seriler }: { veri: GelirNoktasi[]; seriler: SubeSerisi[] }) {
  const aylar = [...new Set(veri.map((v) => v.ay))].sort();
  const deger = new Map(veri.map((v) => [`${v.ay}|${v.sube_id}`, v]));
  return (
    <details className="group mt-3 text-sm">
      <summary className="inline-flex min-h-8 cursor-pointer items-center rounded-md font-medium text-kiremit-metin underline-offset-4 hover:underline">
        Tablo olarak göster
      </summary>
      <div className="mt-2 overflow-x-auto rounded-lg border border-border">
        <table className="w-full min-w-[640px] text-sm">
          <caption className="sr-only">Şube ve aya göre gelir (TL)</caption>
          <thead>
            <tr className="bg-muted/50 text-left text-xs text-muted-foreground">
              <th scope="col" className="px-3 py-2 font-semibold">
                Ay
              </th>
              {seriler.map((s) => (
                <th key={s.id} scope="col" className="px-3 py-2 text-right font-semibold">
                  {s.kisaAd}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {aylar.map((ay) => (
              <tr key={ay} className="border-t border-border/70">
                <th scope="row" className="px-3 py-1.5 text-left font-medium capitalize">
                  {ayAdi(ay)}
                </th>
                {seriler.map((s) => {
                  const v = deger.get(`${ay}|${s.id}`);
                  return (
                    <td key={s.id} className="px-3 py-1.5 text-right tabular" title={v ? `${sayi(v.kiralama_sayisi)} kiralama` : undefined}>
                      {v ? para(v.toplam_gelir) : "—"}
                    </td>
                  );
                })}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </details>
  );
}
