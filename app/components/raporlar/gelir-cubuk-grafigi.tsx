"use client";

import { Bar, BarChart, CartesianGrid, Cell, LabelList, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { kisaPara, para, sayi } from "@/lib/bicim";
import { subeRengi } from "@/components/grafikler/gelir-verisi";

export interface SubeToplami {
  sube_id: number;
  kisaAd: string;
  gelir: number;
  kiralama: number;
}

/**
 * Şube başına toplam gelir — yatay çubuk (büyüklük karşılaştırması).
 * Çubuklar büyükten küçüğe; renk şubeye bağlı (çizgi grafikteki ile aynı),
 * şube adı eksende yazılı olduğu için kimlik renge dayanmaz. Değer çubuk
 * ucunda; ayrıntı ipucunda.
 */
export function GelirCubukGrafigi({ veri, baslik }: { veri: SubeToplami[]; baslik: string }) {
  const sirali = [...veri].sort((a, b) => b.gelir - a.gelir);
  return (
    <figure aria-label={baslik} className="min-w-0">
      <div className="h-72 w-full" role="img" aria-label={`${baslik}. ${sirali.map((s) => `${s.kisaAd} ${para(s.gelir)}`).join(", ")}.`}>
        <ResponsiveContainer width="100%" height="100%">
          <BarChart data={sirali} layout="vertical" margin={{ top: 4, right: 72, bottom: 4, left: 8 }} barCategoryGap={10}>
            <CartesianGrid horizontal={false} stroke="var(--kum)" strokeWidth={1} />
            <XAxis type="number" tickFormatter={(v: number) => kisaPara(v)} tickLine={false} axisLine={false} tick={{ fill: "var(--muted-foreground)", fontSize: 12 }} />
            <YAxis
              type="category"
              dataKey="kisaAd"
              width={128}
              tickLine={false}
              axisLine={{ stroke: "var(--kum)" }}
              tick={{ fill: "var(--foreground)", fontSize: 13 }}
            />
            <Tooltip cursor={{ fill: "var(--muted)", opacity: 0.6 }} content={<CubukIpucu />} />
            <Bar dataKey="gelir" radius={[0, 4, 4, 0]} isAnimationActive={false}>
              {sirali.map((s) => (
                <Cell key={s.sube_id} fill={subeRengi(s.sube_id)} />
              ))}
              <LabelList dataKey="gelir" position="right" formatter={(v: unknown) => kisaPara(Number(v))} fill="var(--foreground)" fontSize={12} />
            </Bar>
          </BarChart>
        </ResponsiveContainer>
      </div>
    </figure>
  );
}

function CubukIpucu({ active, payload }: { active?: boolean; payload?: readonly { payload?: SubeToplami }[] }) {
  const s = active ? payload?.[0]?.payload : undefined;
  if (!s) return null;
  return (
    <div className="min-w-48 rounded-xl border border-border bg-popover p-3 text-sm shadow-sicak-lg">
      <p className="flex items-center gap-2 font-semibold">
        <span aria-hidden="true" className="size-2.5 rounded-sm" style={{ background: subeRengi(s.sube_id) }} />
        {s.kisaAd}
      </p>
      <p className="mt-1.5 flex justify-between gap-4">
        <span className="text-muted-foreground">Gelir</span>
        <span className="font-medium tabular">{para(s.gelir)}</span>
      </p>
      <p className="flex justify-between gap-4">
        <span className="text-muted-foreground">Kiralama</span>
        <span className="font-medium tabular">{sayi(s.kiralama)}</span>
      </p>
    </div>
  );
}
