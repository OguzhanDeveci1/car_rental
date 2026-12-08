import { CircleCheck, ShieldX } from "lucide-react";
import { KodBlogu } from "@/components/ortak/kod-blogu";
import type { Deneme } from "@/lib/sorgular/guvenlik";

/** Bir denemenin sonucu: satırlar (başarılı) ya da veritabanının hata mesajı. */
export function DenemeSonucu({ sonuc, geriAlindi = true }: { sonuc: Deneme; geriAlindi?: boolean }) {
  if (!sonuc.ok) {
    return (
      <div className="grid gap-2">
        <p className="flex items-center gap-2 text-sm font-semibold text-hata">
          <ShieldX aria-hidden="true" className="size-4" />
          Veritabanı reddetti{sonuc.kod ? ` · SQLSTATE ${sonuc.kod}` : ""}
        </p>
        <KodBlogu tur="hata" baslik="Veritabanının yanıtı">{`ERROR:  ${sonuc.mesaj}`}</KodBlogu>
      </div>
    );
  }
  return (
    <div className="grid gap-2">
      <p className="flex items-center gap-2 text-sm font-semibold text-basari-metin">
        <CircleCheck aria-hidden="true" className="size-4" />
        Başarılı · {sonuc.satirlar.length} satır{geriAlindi ? " · işlem geri alındı (ROLLBACK)" : ""}
      </p>
      <SonucTablosu kolonlar={sonuc.kolonlar} satirlar={sonuc.satirlar} />
    </div>
  );
}

export function SonucTablosu({ kolonlar, satirlar }: { kolonlar: string[]; satirlar: Record<string, unknown>[] }) {
  if (satirlar.length === 0) return <p className="text-sm text-muted-foreground">Satır yok.</p>;
  return (
    <div className="relative overflow-x-auto rounded-lg border border-border">
      <table className="w-full border-collapse font-mono text-xs" translate="no">
        <thead>
          <tr className="bg-muted/60">
            {kolonlar.map((k) => (
              <th key={k} scope="col" className="px-3 py-2 text-left font-semibold whitespace-nowrap">
                {k}
              </th>
            ))}
          </tr>
        </thead>
        <tbody className="divide-y divide-border">
          {satirlar.map((s, i) => (
            <tr key={i}>
              {kolonlar.map((k) => (
                <td key={k} className="px-3 py-1.5 whitespace-nowrap">
                  {s[k] == null ? <span className="text-muted-foreground">NULL</span> : String(s[k])}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** Gösterilen SQL: işlemin tamamı (rol geçişi ve geri alma dahil). */
export function islemMetni(kullanici: string, sql: string, geriAl = true) {
  return `BEGIN;\nSET LOCAL ROLE ${kullanici};\n\n${sql}\n\n${geriAl ? "ROLLBACK;  -- gösterim: hiçbir değişiklik kalıcı olmaz" : "COMMIT;"}`;
}
