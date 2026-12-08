"use client";

import { CartesianGrid, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { ayAdi, kisaAy, kisaPara, para } from "@/lib/bicim";
import { ayaGorePivot, seriler, type GelirNoktasi, type SubeSerisi } from "./gelir-verisi";
import { GelirTablosu, Lejant } from "./grafik-parcalari";

/**
 * Şube bazlı aylık gelir — çizgi grafik (zaman içindeki değişim).
 * Tek eksen; 2px çizgiler; yatay, ince ve silik ızgara; HTML lejant;
 * üzerine gelince o ayın tüm şubelerini sıralı gösteren ipucu; tablo görünümü.
 */
export function GelirCizgiGrafigi({ veri, baslik }: { veri: GelirNoktasi[]; baslik: string }) {
  const s = seriler(veri);
  const satirlar = ayaGorePivot(veri);

  return (
    <figure aria-label={baslik} className="min-w-0">
      <Lejant seriler={s} />
      <div className="mt-3 h-72 w-full" role="img" aria-label={`${baslik}. Ayrıntılar için aşağıdaki tabloyu açın.`}>
        <ResponsiveContainer width="100%" height="100%">
          <LineChart data={satirlar} margin={{ top: 8, right: 12, bottom: 0, left: 4 }}>
            <CartesianGrid vertical={false} stroke="var(--kum)" strokeWidth={1} />
            <XAxis
              dataKey="ay"
              tickFormatter={(v: string) => kisaAy(v)}
              tickLine={false}
              axisLine={{ stroke: "var(--kum)" }}
              tick={{ fill: "var(--muted-foreground)", fontSize: 12 }}
              interval="preserveStartEnd"
              minTickGap={16}
            />
            <YAxis
              tickFormatter={(v: number) => kisaPara(v)}
              tickLine={false}
              axisLine={false}
              tick={{ fill: "var(--muted-foreground)", fontSize: 12 }}
              width={72}
            />
            <Tooltip content={(p) => <GelirIpucu active={p.active} payload={p.payload} label={p.label} seriler={s} />} cursor={{ stroke: "var(--taupe)", strokeWidth: 1 }} />
            {s.map((seri) => (
              <Line
                key={seri.id}
                type="monotone"
                dataKey={`s${seri.id}`}
                name={seri.kisaAd}
                stroke={seri.renk}
                strokeWidth={2}
                strokeLinecap="round"
                strokeLinejoin="round"
                dot={false}
                activeDot={{ r: 4.5, fill: seri.renk, stroke: "var(--card)", strokeWidth: 2 }}
                isAnimationActive={false}
              />
            ))}
          </LineChart>
        </ResponsiveContainer>
      </div>
      <GelirTablosu veri={veri} seriler={s} />
    </figure>
  );
}

interface IpucuOgesi {
  dataKey?: unknown;
  value?: unknown;
}

function GelirIpucu({
  active,
  payload,
  label,
  seriler: s,
}: {
  active?: boolean;
  payload?: readonly IpucuOgesi[];
  label?: unknown;
  seriler: SubeSerisi[];
}) {
  if (!active || !payload?.length) return null;
  const satirlar = [...payload].sort((a, b) => Number(b.value ?? 0) - Number(a.value ?? 0));
  const toplam = satirlar.reduce((t, p) => t + Number(p.value ?? 0), 0);
  return (
    <div className="min-w-56 rounded-xl border border-border bg-popover p-3 text-sm shadow-sicak-lg">
      <p className="font-semibold capitalize">{ayAdi(String(label))}</p>
      <ul className="mt-2 space-y-1">
        {satirlar.map((p) => {
          const seri = s.find((x) => `s${x.id}` === p.dataKey);
          return (
            <li key={String(p.dataKey)} className="flex items-center gap-2">
              <span aria-hidden="true" className="h-0.5 w-3 rounded-full" style={{ background: seri?.renk }} />
              <span className="flex-1 text-muted-foreground">{seri?.kisaAd}</span>
              <span className="font-medium tabular">{para(Number(p.value))}</span>
            </li>
          );
        })}
      </ul>
      <p className="mt-2 flex justify-between border-t border-border pt-2 font-semibold">
        <span>Toplam</span>
        <span className="tabular">{para(toplam)}</span>
      </p>
    </div>
  );
}
