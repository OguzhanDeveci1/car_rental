"use client";

import { useEffect, useRef, useState, useTransition } from "react";
import Link from "next/link";
import { useForm, useWatch } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import type { z } from "zod";
import { toast } from "sonner";
import { ArrowLeft, ArrowRight, CalendarCheck2, CalendarX2, Check, CircleCheckBig, Loader2, Search, ShieldAlert, UserRound } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Alan } from "@/components/ortak/form-alanlari";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { Plaka } from "@/components/ortak/plaka";
import { SegmentRozeti } from "@/components/ortak/segment-rozeti";
import { YeniMusteri } from "@/components/musteriler/yeni-musteri";
import { FiyatOnizleme } from "@/components/araclar/fiyat";
import { aracOnizle, kiralamaOlusturEylemi, musteriAra } from "@/app/(uygulama)/kiralama/actions";
import { gunSayisi, para, sayi, tarih } from "@/lib/bicim";
import type { KullaniciHatasi } from "@/lib/hatalar";
import { kiralamaSemasi, tarihAraligiSemasi, type KiralamaGirdisi } from "@/lib/semalar";
import type { AracOnizleme, AracSecenegi } from "@/lib/sorgular/araclar";
import type { MaskeliMusteri } from "@/lib/sorgular/musteriler";
import { cn } from "@/lib/utils";

type Yukleme<T> = { durum: "bos" } | { durum: "yukleniyor" } | { durum: "hata"; hata: KullaniciHatasi } | { durum: "hazir"; veri: T };

const ADIMLAR = ["Araç ve tarih", "Müşteri", "Özet ve onay"] as const;

export function KiralamaSihirbazi({
  araclar,
  personel,
  bugun,
  baslangicDegerleri,
}: {
  araclar: AracSecenegi[];
  personel: string;
  bugun: string;
  baslangicDegerleri: { aracId?: number; baslangic: string; bitis: string };
}) {
  const [adim, setAdim] = useState(0);
  const adimBaslikRef = useRef<HTMLHeadingElement>(null);
  const ilkCizim = useRef(true);

  const form = useForm<z.input<typeof kiralamaSemasi>, unknown, KiralamaGirdisi>({
    resolver: zodResolver(kiralamaSemasi),
    defaultValues: { aracId: baslangicDegerleri.aracId ?? 0, musteriId: 0, baslangic: baslangicDegerleri.baslangic, bitis: baslangicDegerleri.bitis },
    mode: "onChange",
  });
  const [aracId, musteriId, baslangic, bitis] = useWatch({ control: form.control, name: ["aracId", "musteriId", "baslangic", "bitis"] }) as [
    number,
    number,
    string,
    string,
  ];

  // Adım değişince odak adım başlığına (klavye ve ekran okuyucu için).
  useEffect(() => {
    if (ilkCizim.current) {
      ilkCizim.current = false;
      return;
    }
    adimBaslikRef.current?.focus();
  }, [adim]);

  // --- 1. adım: müsaitlik ve fiyat önizlemesi (fn_arac_musait_mi, fn_kiralama_ucreti)
  const tarihGecerli = tarihAraligiSemasi.safeParse({ baslangic, bitis });
  const tarihHatasi = !tarihGecerli.success ? tarihGecerli.error.issues[0].message : baslangic < bugun ? "Başlangıç tarihi geçmişte olamaz." : undefined;
  // Sonuç, hangi istek için geldiğiyle (anahtar) birlikte saklanır; görünen
  // durum bundan türetilir (effect içinde durum eşitlemesi yapılmaz).
  const onizlemeAnahtari = aracId && !tarihHatasi ? `${aracId}|${baslangic}|${bitis}` : null;
  const [onizlemeSonucu, setOnizlemeSonucu] = useState<{ anahtar: string; sonuc: Yukleme<AracOnizleme | null> } | null>(null);
  useEffect(() => {
    if (!onizlemeAnahtari) return;
    let iptal = false;
    const [id, b, e] = onizlemeAnahtari.split("|");
    aracOnizle(Number(id), b, e).then(
      (s) => !iptal && setOnizlemeSonucu({ anahtar: onizlemeAnahtari, sonuc: s.ok ? { durum: "hazir", veri: s.veri } : { durum: "hata", hata: s.hata } }),
      () =>
        !iptal &&
        setOnizlemeSonucu({
          anahtar: onizlemeAnahtari,
          sonuc: { durum: "hata", hata: { tur: "baglanti", baslik: "Sunucuya ulaşılamadı", mesaj: "Bağlantınızı kontrol edip tekrar deneyin." } },
        }),
    );
    return () => {
      iptal = true;
    };
  }, [onizlemeAnahtari]);
  const onizleme: Yukleme<AracOnizleme | null> = !onizlemeAnahtari
    ? { durum: "bos" }
    : onizlemeSonucu?.anahtar === onizlemeAnahtari
      ? onizlemeSonucu.sonuc
      : { durum: "yukleniyor" };

  // --- 2. adım: müşteri arama (v_musteri_maskeli), yazmayı 300 ms bekleyerek
  const [aramaMetni, setAramaMetni] = useState("");
  const [musteriler, setMusteriler] = useState<Yukleme<MaskeliMusteri[]>>({ durum: "bos" });
  const [seciliMusteri, setSeciliMusteri] = useState<MaskeliMusteri | null>(null);
  useEffect(() => {
    if (adim !== 1) return;
    let iptal = false;
    const zamanlayici = setTimeout(() => {
      setMusteriler({ durum: "yukleniyor" });
      musteriAra(aramaMetni).then(
        (s) => !iptal && setMusteriler(s.ok ? { durum: "hazir", veri: s.veri } : { durum: "hata", hata: s.hata }),
        () => !iptal && setMusteriler({ durum: "hata", hata: { tur: "baglanti", baslik: "Sunucuya ulaşılamadı", mesaj: "Tekrar deneyin." } }),
      );
    }, 300);
    return () => {
      iptal = true;
      clearTimeout(zamanlayici);
    };
  }, [aramaMetni, adim]);

  const musteriSec = (m: MaskeliMusteri) => {
    setSeciliMusteri(m);
    form.setValue("musteriId", m.musteri_id, { shouldValidate: true });
  };

  // --- 3. adım: onay (CALL sp_kiralama_olustur)
  const [bekliyor, baslat] = useTransition();
  const [gonderimHatasi, setGonderimHatasi] = useState<KullaniciHatasi | null>(null);
  const [tamamlanan, setTamamlanan] = useState<{ id: number; bildirimler: string[] } | null>(null);

  const onayla = form.handleSubmit((girdi) => {
    setGonderimHatasi(null);
    baslat(async () => {
      const s = await kiralamaOlusturEylemi(girdi);
      if (s.ok) {
        setTamamlanan({ id: s.veri, bildirimler: s.bildirimler });
        toast.success(`Kiralama #${s.veri} oluşturuldu`, { description: s.bildirimler[0] });
      } else {
        setGonderimHatasi(s.hata);
        toast.error(s.hata.baslik, { description: s.hata.mesaj });
      }
    });
  });

  const seciliArac = araclar.find((a) => a.arac_id === Number(aracId));
  const onizlemeVeri = onizleme.durum === "hazir" ? onizleme.veri : null;
  const adim1Tamam = Boolean(seciliArac && !tarihHatasi && onizlemeVeri?.tarihte_musait);

  if (tamamlanan) {
    return (
      <section role="status" className="mx-auto max-w-2xl rounded-2xl border border-border bg-card p-8 text-center shadow-sicak">
        <span aria-hidden="true" className="mx-auto grid size-14 place-items-center rounded-2xl bg-basari-zemin text-basari-metin">
          <CircleCheckBig className="size-7" />
        </span>
        <h2 className="mt-4 text-2xl font-semibold">Kiralama #{tamamlanan.id} oluşturuldu</h2>
        {tamamlanan.bildirimler.map((b) => (
          <p key={b} className="mt-2 text-sm text-muted-foreground">
            {b}
          </p>
        ))}
        <div className="mt-6 flex flex-wrap justify-center gap-2">
          <Button asChild>
            <Link href="/kiralamalar">Aktif kiralamalara git</Link>
          </Button>
          <Button
            variant="outline"
            onClick={() => {
              setTamamlanan(null);
              setSeciliMusteri(null);
              form.reset({ aracId: 0, musteriId: 0, baslangic, bitis });
              setAdim(0);
            }}
          >
            Yeni kiralama başlat
          </Button>
        </div>
      </section>
    );
  }

  return (
    <div className="grid gap-6 lg:grid-cols-[minmax(0,1fr)_20rem]">
      <form onSubmit={onayla} noValidate className="min-w-0 rounded-xl border border-border bg-card shadow-sicak">
        <ol aria-label="Adımlar" className="flex flex-wrap gap-x-6 gap-y-2 border-b border-border px-5 py-4">
          {ADIMLAR.map((a, i) => (
            <li key={a} aria-current={i === adim ? "step" : undefined} className="flex items-center gap-2 text-sm">
              <span
                aria-hidden="true"
                className={cn(
                  "grid size-7 place-items-center rounded-full text-xs font-semibold",
                  i < adim ? "bg-basari text-white" : i === adim ? "bg-kiremit text-bej-acik" : "bg-muted text-muted-foreground",
                )}
              >
                {i < adim ? <Check className="size-4" /> : i + 1}
              </span>
              <span className={i === adim ? "font-semibold" : "text-muted-foreground"}>{a}</span>
              {i < adim && <span className="sr-only">(tamamlandı)</span>}
            </li>
          ))}
        </ol>

        <div className="p-5">
          <h2 ref={adimBaslikRef} tabIndex={-1} className="text-xl font-semibold outline-none">
            {adim + 1}. {ADIMLAR[adim]}
          </h2>

          {adim === 0 && (
            <AracVeTarihAdimi
              araclar={araclar}
              seciliId={Number(aracId)}
              sec={(id) => form.setValue("aracId", id, { shouldValidate: true })}
              baslangicAlani={form.register("baslangic")}
              bitisAlani={form.register("bitis")}
              bugun={bugun}
              tarihHatasi={tarihHatasi}
              onizleme={onizleme}
            />
          )}

          {adim === 1 && (
            <MusteriAdimi
              aramaMetni={aramaMetni}
              setAramaMetni={setAramaMetni}
              musteriler={musteriler}
              seciliId={Number(musteriId)}
              bugun={bugun}
              sec={musteriSec}
              eklendi={(m) => {
                // Yeni kayıt hemen listelenir ve seçilir (arama metni aynı kalsa da).
                setAramaMetni(`${m.ad} ${m.soyad}`);
                setMusteriler({ durum: "hazir", veri: [m] });
                musteriSec(m);
              }}
            />
          )}

          {adim === 2 && seciliArac && seciliMusteri && onizlemeVeri && (
            <OzetAdimi arac={onizlemeVeri} musteri={seciliMusteri} personel={personel} baslangic={baslangic} bitis={bitis} hata={gonderimHatasi} geri={setAdim} />
          )}
        </div>

        <div className="flex items-center justify-between gap-3 border-t border-border px-5 py-4">
          <Button type="button" variant="outline" onClick={() => setAdim((a) => a - 1)} disabled={adim === 0 || bekliyor} className="gap-1.5">
            <ArrowLeft aria-hidden="true" />
            Geri
          </Button>
          {adim < 2 ? (
            // Ayrı key: React aynı <button> öğesini type="submit"e çevirirse
            // "Devam" tıklaması formu onaysız gönderir.
            <Button
              key="devam"
              type="button"
              size="lg"
              className="gap-1.5"
              disabled={adim === 0 ? !adim1Tamam : !musteriId}
              onClick={() => setAdim((a) => a + 1)}
            >
              Devam
              <ArrowRight aria-hidden="true" />
            </Button>
          ) : (
            <Button key="onayla" type="submit" size="lg" className="gap-1.5" disabled={bekliyor}>
              {bekliyor ? <Loader2 aria-hidden="true" className="animate-spin" /> : <Check aria-hidden="true" />}
              {bekliyor ? "Kiralama oluşturuluyor…" : "Onayla ve kirala"}
            </Button>
          )}
        </div>
      </form>

      <SecimOzeti arac={seciliArac} onizleme={onizlemeVeri} musteri={seciliMusteri} baslangic={baslangic} bitis={bitis} tarihHatasi={tarihHatasi} />
    </div>
  );
}

function AracVeTarihAdimi({
  araclar,
  seciliId,
  sec,
  baslangicAlani,
  bitisAlani,
  bugun,
  tarihHatasi,
  onizleme,
}: {
  araclar: AracSecenegi[];
  seciliId: number;
  sec: (id: number) => void;
  baslangicAlani: ReturnType<ReturnType<typeof useForm>["register"]>;
  bitisAlani: ReturnType<ReturnType<typeof useForm>["register"]>;
  bugun: string;
  tarihHatasi?: string;
  onizleme: Yukleme<AracOnizleme | null>;
}) {
  const [filtre, setFiltre] = useState("");
  const f = filtre.toLocaleLowerCase("tr").trim();
  const gorunen = f ? araclar.filter((a) => `${a.plaka} ${a.marka_model} ${a.segment}`.toLocaleLowerCase("tr").includes(f)) : araclar;

  return (
    <div className="mt-4 grid gap-5">
      <div className="grid gap-4 sm:grid-cols-2">
        <Alan id="s-baslangic" etiket="Başlangıç tarihi" hata={undefined}>
          <Input id="s-baslangic" type="date" min={bugun} {...baslangicAlani} aria-invalid={Boolean(tarihHatasi)} aria-describedby={tarihHatasi ? "s-bitis-hata" : undefined} />
        </Alan>
        <Alan id="s-bitis" etiket="Bitiş tarihi" hata={tarihHatasi} aciklama="1–90 gün; 7+ günde %10, 30+ günde %20 indirim">
          <Input id="s-bitis" type="date" min={bugun} {...bitisAlani} aria-invalid={Boolean(tarihHatasi)} />
        </Alan>
      </div>

      <fieldset className="min-w-0">
        <legend className="text-sm font-medium">Araç</legend>
        <div className="relative mt-1.5">
          <label htmlFor="s-arac-ara" className="sr-only">
            Araç listesinde ara
          </label>
          <Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-taupe" />
          <Input
            id="s-arac-ara"
            type="search"
            value={filtre}
            onChange={(e) => setFiltre(e.target.value)}
            placeholder="Plaka, marka ya da model…"
            autoComplete="off"
            spellCheck={false}
            className="pl-9"
          />
        </div>
        <p className="mt-1 text-xs text-muted-foreground" aria-live="polite">
          {sayi(gorunen.length)} / {sayi(araclar.length)} araç
        </p>
        <ul className="mt-2 max-h-80 divide-y divide-border overflow-y-auto overscroll-contain rounded-lg border border-border">
          {gorunen.map((a) => (
            <li key={a.arac_id}>
              <label
                className={cn(
                  "flex cursor-pointer items-center gap-3 px-3 py-2.5 transition-colors hover:bg-muted/60 has-[:focus-visible]:bg-muted",
                  seciliId === a.arac_id && "bg-accent/60 hover:bg-accent/60",
                )}
              >
                <input
                  type="radio"
                  name="arac"
                  value={a.arac_id}
                  checked={seciliId === a.arac_id}
                  onChange={() => sec(a.arac_id)}
                  className="size-4 accent-[var(--kiremit)]"
                />
                <Plaka plaka={a.plaka} />
                <span className="min-w-0 flex-1 truncate text-sm font-medium">{a.marka_model}</span>
                <SegmentRozeti segment={a.segment} className="hidden sm:inline-flex" />
                <span className="text-sm tabular">{para(a.gunluk_ucret)}</span>
              </label>
            </li>
          ))}
          {gorunen.length === 0 && <li className="px-3 py-6 text-center text-sm text-muted-foreground">&quot;{filtre}&quot; ile eşleşen araç yok.</li>}
        </ul>
      </fieldset>

      <div aria-live="polite">
        {onizleme.durum === "yukleniyor" && (
          <p className="flex items-center gap-2 text-sm text-muted-foreground">
            <Loader2 aria-hidden="true" className="size-4 animate-spin" />
            Müsaitlik kontrol ediliyor…
          </p>
        )}
        {onizleme.durum === "hata" && <HataKutusu hata={onizleme.hata} />}
        {onizleme.durum === "hazir" && onizleme.veri === null && (
          <HataKutusu hata={{ tur: "bulunamadi", baslik: "Araç görünmüyor", mesaj: "Bu araç rolünüzün görebildiği araçlar arasında değil (RLS)." }} />
        )}
        {onizleme.durum === "hazir" && onizleme.veri && !onizleme.veri.tarihte_musait && (
          <p role="alert" className="flex items-center gap-2 rounded-lg bg-hata-zemin px-3 py-2 text-sm font-medium text-hata">
            <CalendarX2 aria-hidden="true" className="size-4" />
            Araç seçilen tarihlerde dolu (fn_arac_musait_mi). Başka tarih ya da araç seçin.
          </p>
        )}
        {onizleme.durum === "hazir" && onizleme.veri?.tarihte_musait && (
          <p className="flex items-center gap-2 rounded-lg bg-basari-zemin px-3 py-2 text-sm font-medium text-basari-metin">
            <CalendarCheck2 aria-hidden="true" className="size-4" />
            Araç seçilen tarihlerde müsait.
          </p>
        )}
      </div>
    </div>
  );
}

function MusteriAdimi({
  aramaMetni,
  setAramaMetni,
  musteriler,
  seciliId,
  bugun,
  sec,
  eklendi,
}: {
  aramaMetni: string;
  setAramaMetni: (v: string) => void;
  musteriler: Yukleme<MaskeliMusteri[]>;
  seciliId: number;
  bugun: string;
  sec: (m: MaskeliMusteri) => void;
  eklendi: (m: MaskeliMusteri) => void;
}) {
  return (
    <div className="mt-4">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-end">
        <div role="search" className="relative min-w-0 flex-1">
          <label htmlFor="s-musteri-ara" className="text-sm font-medium">
            Müşteri ara (ad ya da soyad)
          </label>
          <Search aria-hidden="true" className="pointer-events-none absolute bottom-2.5 left-3 size-4 text-taupe" />
          <Input
            id="s-musteri-ara"
            type="search"
            value={aramaMetni}
            onChange={(e) => setAramaMetni(e.target.value)}
            placeholder="Örn. Yılmaz"
            autoComplete="off"
            spellCheck={false}
            className="mt-1.5 pl-9"
            autoFocus
          />
        </div>
        <YeniMusteri bugun={bugun} eklendi={eklendi} variant="outline" />
      </div>
      <p className="mt-1.5 flex items-center gap-1.5 text-xs text-muted-foreground">
        <ShieldAlert aria-hidden="true" className="size-3.5 text-taupe" />
        Kimlik ve iletişim bilgileri <code className="font-mono">v_musteri_maskeli</code> üzerinden maskeli gelir.
      </p>

      <div aria-live="polite" aria-busy={musteriler.durum === "yukleniyor"} className="mt-3">
        {musteriler.durum === "yukleniyor" && (
          <p className="flex items-center gap-2 py-4 text-sm text-muted-foreground">
            <Loader2 aria-hidden="true" className="size-4 animate-spin" />
            Aranıyor…
          </p>
        )}
        {musteriler.durum === "hata" && <HataKutusu hata={musteriler.hata} />}
        {musteriler.durum === "hazir" && musteriler.veri.length === 0 && (
          <p className="rounded-lg border border-dashed border-kum px-3 py-6 text-center text-sm text-muted-foreground">
            &quot;{aramaMetni}&quot; ile eşleşen müşteri yok. Adın bir kısmını yazmayı deneyin ya da &quot;Yeni müşteri&quot; ile kaydedin.
          </p>
        )}
        {musteriler.durum === "hazir" && musteriler.veri.length > 0 && (
          <fieldset>
            <legend className="sr-only">Müşteri seçin</legend>
            <ul className="max-h-96 divide-y divide-border overflow-y-auto overscroll-contain rounded-lg border border-border">
              {musteriler.veri.map((m) => (
                <li key={m.musteri_id}>
                  <label
                    className={cn(
                      "flex cursor-pointer items-center gap-3 px-3 py-2.5 transition-colors hover:bg-muted/60 has-[:focus-visible]:bg-muted",
                      seciliId === m.musteri_id && "bg-accent/60 hover:bg-accent/60",
                    )}
                  >
                    <input
                      type="radio"
                      name="musteri"
                      value={m.musteri_id}
                      checked={seciliId === m.musteri_id}
                      onChange={() => sec(m)}
                      className="size-4 accent-[var(--kiremit)]"
                    />
                    <span className="min-w-0 flex-1">
                      <span className="block truncate text-sm font-medium">
                        {m.ad} {m.soyad}
                      </span>
                      <span className="block truncate font-mono text-xs text-muted-foreground" translate="no">
                        TC {m.tc_no_maskeli} · {m.telefon_maskeli}
                      </span>
                    </span>
                    <span className="hidden text-right text-xs text-muted-foreground sm:block">
                      {m.yas} yaş
                      <br />
                      ehliyet {m.ehliyet_yili} yıl
                    </span>
                    {!m.kiralayabilir && (
                      <span className="rounded-full bg-uyari-zemin px-2 py-0.5 text-xs font-semibold text-uyari-metin">Şartları sağlamıyor</span>
                    )}
                  </label>
                </li>
              ))}
            </ul>
            <p className="mt-1.5 text-xs text-muted-foreground">İlk 25 sonuç gösterilir.</p>
          </fieldset>
        )}
      </div>
    </div>
  );
}

function OzetAdimi({
  arac,
  musteri,
  personel,
  baslangic,
  bitis,
  hata,
  geri,
}: {
  arac: AracOnizleme;
  musteri: MaskeliMusteri;
  personel: string;
  baslangic: string;
  bitis: string;
  hata: KullaniciHatasi | null;
  geri: (adim: number) => void;
}) {
  const indirimsiz = arac.gunluk_ucret * arac.gun;
  return (
    <div className="mt-4 grid gap-5">
      {hata && (
        <HataKutusu hata={hata}>
          {(hata.tur === "cakisma" || hata.tur === "durum") && (
            <button type="button" onClick={() => geri(0)} className="mt-2 text-sm font-medium text-kiremit-metin underline underline-offset-4">
              Araç ya da tarih değiştir
            </button>
          )}
          {hata.tur === "kural" && (
            <button type="button" onClick={() => geri(1)} className="mt-2 text-sm font-medium text-kiremit-metin underline underline-offset-4">
              Başka bir müşteri seç
            </button>
          )}
        </HataKutusu>
      )}
      <dl className="grid gap-x-6 gap-y-4 sm:grid-cols-2">
        <OzetSatiri etiket="Araç">
          <span className="flex flex-wrap items-center gap-2">
            <Plaka plaka={arac.plaka} /> {arac.marka_model}
          </span>
        </OzetSatiri>
        <OzetSatiri etiket="Şube">{arac.sube_adi}</OzetSatiri>
        <OzetSatiri etiket="Müşteri">
          {musteri.ad} {musteri.soyad}{" "}
          <span className="font-mono text-xs text-muted-foreground" translate="no">
            ({musteri.tc_no_maskeli})
          </span>
        </OzetSatiri>
        <OzetSatiri etiket="İşlemi yapan">{personel}</OzetSatiri>
        <OzetSatiri etiket="Tarihler">
          {tarih(baslangic)} – {tarih(bitis)}
        </OzetSatiri>
        <OzetSatiri etiket="Gün sayısı">{arac.gun} gün</OzetSatiri>
      </dl>
      <div className="rounded-xl bg-muted/60 p-4">
        <dl className="space-y-1.5 text-sm">
          <div className="flex justify-between">
            <dt className="text-muted-foreground">
              {arac.gun} gün × {para(arac.gunluk_ucret)}
            </dt>
            <dd className="tabular">{para(indirimsiz)}</dd>
          </div>
          <div className="flex justify-between">
            <dt className="text-muted-foreground">İndirim (Kural 5)</dt>
            <dd className={cn("tabular", arac.indirim_orani > 0 && "font-semibold text-basari-metin")}>
              {arac.indirim_orani > 0 ? `−${para(indirimsiz - arac.toplam_ucret)} (%${Math.round(arac.indirim_orani * 100)})` : "Yok"}
            </dd>
          </div>
          <div className="flex justify-between border-t border-border pt-2 text-base font-semibold">
            <dt>Toplam tutar</dt>
            <dd className="tabular">{para(arac.toplam_ucret)}</dd>
          </div>
        </dl>
      </div>
      {!musteri.kiralayabilir && (
        <p className="flex gap-2 rounded-lg bg-uyari-zemin px-3 py-2 text-sm">
          <UserRound aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-uyari-metin" />
          Bu müşteri bugün itibarıyla yaş ya da ehliyet şartını (Kural 2) sağlamıyor görünüyor. Onaylarsanız veritabanı kararı verecek.
        </p>
      )}
      <p className="text-xs text-muted-foreground">
        Onayladığınızda <code className="font-mono">CALL sp_kiralama_olustur(…)</code> çalışır. Günlük ücret kiralama kaydına kopyalanır (Kural 10).
      </p>
    </div>
  );
}

function OzetSatiri({ etiket, children }: { etiket: string; children: React.ReactNode }) {
  return (
    <div className="min-w-0">
      <dt className="text-xs font-medium tracking-wide text-muted-foreground uppercase">{etiket}</dt>
      <dd className="mt-0.5 text-sm font-medium kirilabilir">{children}</dd>
    </div>
  );
}

/** Sağdaki yapışkan özet kartı: seçimler adım adım burada birikir. */
function SecimOzeti({
  arac,
  onizleme,
  musteri,
  baslangic,
  bitis,
  tarihHatasi,
}: {
  arac?: AracSecenegi;
  onizleme: AracOnizleme | null;
  musteri: MaskeliMusteri | null;
  baslangic: string;
  bitis: string;
  tarihHatasi?: string;
}) {
  const gun = !tarihHatasi ? gunSayisi(baslangic, bitis) : null;
  return (
    <aside aria-label="Seçim özeti" className="h-fit rounded-xl border border-border bg-card p-5 shadow-sicak lg:sticky lg:top-24">
      <h2 className="font-heading text-lg font-semibold">Seçiminiz</h2>
      <dl className="mt-3 space-y-3 text-sm">
        <div>
          <dt className="text-xs text-muted-foreground">Araç</dt>
          <dd className="mt-0.5">{arac ? <span className="flex flex-wrap items-center gap-2"><Plaka plaka={arac.plaka} /> {arac.marka_model}</span> : <span className="text-muted-foreground">Seçilmedi</span>}</dd>
        </div>
        <div>
          <dt className="text-xs text-muted-foreground">Tarihler</dt>
          <dd className="mt-0.5">{gun ? `${tarih(baslangic)} – ${tarih(bitis)} · ${gun} gün` : <span className="text-muted-foreground">Geçerli aralık seçin</span>}</dd>
        </div>
        <div>
          <dt className="text-xs text-muted-foreground">Müşteri</dt>
          <dd className="mt-0.5">{musteri ? `${musteri.ad} ${musteri.soyad}` : <span className="text-muted-foreground">Seçilmedi</span>}</dd>
        </div>
      </dl>
      {onizleme?.tarihte_musait && gun && (
        <div className="mt-4 border-t border-border pt-4">
          <FiyatOnizleme toplam={onizleme.toplam_ucret} gunlukUcret={onizleme.gunluk_ucret} gun={onizleme.gun} indirimOrani={onizleme.indirim_orani} />
        </div>
      )}
    </aside>
  );
}
