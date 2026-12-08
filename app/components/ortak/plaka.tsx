import { cn } from "@/lib/utils";

/** Türk plakası görünümünde rozet: solda mavi "TR" şeridi, monospace yazı. */
export function Plaka({ plaka, className }: { plaka: string; className?: string }) {
  return (
    <span
      translate="no"
      className={cn(
        "inline-flex h-6 shrink-0 items-stretch overflow-hidden rounded-[5px] border border-[#2b1d15]/70 bg-white font-mono text-[0.78rem] leading-none font-semibold tracking-wide text-[#1d1410] shadow-sicak-sm",
        className,
      )}
    >
      <span aria-hidden="true" className="flex w-3.5 items-end justify-center bg-[#1f4e9c] pb-0.5 text-[0.42rem] font-bold text-white">
        TR
      </span>
      <span className="flex items-center px-1.5 whitespace-nowrap">{plaka}</span>
    </span>
  );
}
