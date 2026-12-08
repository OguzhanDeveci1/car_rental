"use client";

import { useEffect, useState, useTransition } from "react";
import { useForm, useWatch } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import type { z } from "zod";
import { toast } from "sonner";
import { Loader2, TriangleAlert } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Alan } from "@/components/ortak/form-alanlari";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { Plaka } from "@/components/ortak/plaka";
import { aracIadeEylemi, iadeOnizle } from "@/app/(uygulama)/kiralama/actions";
import { para, sayi, tarih } from "@/lib/bicim";
import type { KullaniciHatasi } from "@/lib/hatalar";
import { iadeSemasi, ODEME_ETIKETLERI, ODEME_YONTEMLERI, type IadeGirdisi } from "@/lib/semalar";
import type { IadeOnizleme } from "@/lib/sorgular/kiralama";

type Onizleme = { durum: "yukleniyor" } | { durum: "hata"; hata: KullaniciHatasi } | { durum: "hazir"; veri: IadeOnizleme | null };

/**
 * "İade al" penceresi: CALL sp_arac_iade. Açılınca iade önizlemesi
 * (km sınırları, fn_gecikme_cezasi) yüklenir. Bakım eşiği aşıldıysa
 * procedure'ün NOTICE'u ayrı bir uyarı olarak gösterilir.
 */
export function IadePenceresi({ kiralamaId, acik, kapat }: { kiralamaId: number; acik: boolean; kapat: () => void }) {
  return (
    <Dialog open={acik} onOpenChange={(a) => !a && kapat()}>
      <DialogContent className="sm:max-w-lg">
        {/* İçerik yalnızca pencere açıkken bağlanır: her açılışta önizleme yeniden yüklenir. */}
        {acik && <IadeIcerigi kiralamaId={kiralamaId} kapat={kapat} />}
      </DialogContent>
    </Dialog>
  );
}

function IadeIcerigi({ kiralamaId, kapat }: { kiralamaId: number; kapat: () => void }) {
  const [onizleme, setOnizleme] = useState<Onizleme>({ durum: "yukleniyor" });
  const [hata, setHata] = useState<KullaniciHatasi | null>(null);
  const [bekliyor, baslat] = useTransition();

  useEffect(() => {
    let iptal = false;
    iadeOnizle(kiralamaId).then(
      (s) => !iptal && setOnizleme(s.ok ? { durum: "hazir", veri: s.veri } : { durum: "hata", hata: s.hata }),
      () => !iptal && setOnizleme({ durum: "hata", hata: { tur: "baglanti", baslik: "Sunucuya ulaşılamadı", mesaj: "Tekrar deneyin." } }),
    );
    return () => {
      iptal = true;
    };
  }, [kiralamaId]);

  const form = useForm<z.input<typeof iadeSemasi>, unknown, IadeGirdisi>({
    resolver: zodResolver(iadeSemasi),
    defaultValues: { kiralamaId, iadeKm: "", odemeYontemi: "nakit", kartSon4: "" },
  });
  const yontem = useWatch({ control: form.control, name: "odemeYontemi" });
  const hatalar = form.formState.errors;

  const gonder = form.handleSubmit((girdi) => {
    setHata(null);
    baslat(async () => {
      const s = await aracIadeEylemi(girdi);
      if (!s.ok) {
        setHata(s.hata);
        toast.error(s.hata.baslik, { description: s.hata.mesaj });
        return;
      }
      const [ozet, ...digerleri] = s.bildirimler;
      // NOTICE "Kiralama #N tamamlandı: ..." ile başlar; başlıkla tekrarlanmasın.
      toast.success(`Kiralama #${kiralamaId} tamamlandı`, { description: ozet?.replace(/^Kiralama #\d+ tamamlandı:\s*/, "") });
      for (const b of digerleri) {
        // "Bakım gerekli: ..." (Kural 9) ya da fazla ödeme bildirimi
        if (b.startsWith("Bakım gerekli")) toast.warning("Araç bakıma alındı", { description: b, duration: 10_000 });
        else toast.info(b, { duration: 8_000 });
      }
      kapat();
    });
  });

  const v = onizleme.durum === "hazir" ? onizleme.veri : null;
  const enAzKm = v ? Math.max(v.baslangic_km, v.arac_km) : 0;

  return (
    <form onSubmit={gonder} noValidate>
      <DialogHeader>
        <DialogTitle className="font-heading text-xl">İade al · Kiralama #{kiralamaId}</DialogTitle>
        <DialogDescription>Araç km&apos;si, ceza ve ödeme sp_arac_iade procedure&apos;ü ile işlenir.</DialogDescription>
      </DialogHeader>

      <div className="mt-4 grid gap-4" aria-busy={onizleme.durum === "yukleniyor"}>
        {onizleme.durum === "yukleniyor" && (
          <p className="flex items-center gap-2 text-sm text-muted-foreground" role="status">
            <Loader2 aria-hidden="true" className="size-4 animate-spin" />
            Kiralama bilgileri yükleniyor…
          </p>
        )}
        {onizleme.durum === "hata" && <HataKutusu hata={onizleme.hata} />}
        {onizleme.durum === "hazir" && !v && (
          <HataKutusu hata={{ tur: "bulunamadi", baslik: "Kiralama bulunamadı", mesaj: "Kiralama artık aktif değil ya da rolünüzün görebildiği kayıtlar arasında değil." }} />
        )}
        {v && (
          <>
            <dl className="grid grid-cols-2 gap-3 rounded-xl bg-muted/60 p-3 text-sm">
              <div>
                <dt className="text-xs text-muted-foreground">Araç</dt>
                <dd className="mt-0.5">
                  <Plaka plaka={v.plaka} />
                </dd>
              </div>
              <div>
                <dt className="text-xs text-muted-foreground">Tarihler</dt>
                <dd className="mt-0.5">
                  {tarih(v.baslangic)} – {tarih(v.bitis)}
                </dd>
              </div>
              <div>
                <dt className="text-xs text-muted-foreground">Başlangıç km</dt>
                <dd className="mt-0.5 tabular">{sayi(v.baslangic_km)}</dd>
              </div>
              <div>
                <dt className="text-xs text-muted-foreground">Kiralama tutarı</dt>
                <dd className="mt-0.5 tabular">{para(v.toplam_ucret)}</dd>
              </div>
            </dl>

            {!v.basladi && (
              <HataKutusu
                hata={{ tur: "durum", baslik: "Kiralama henüz başlamadı", mesaj: "Başlamamış kiralama iade alınamaz; gerekiyorsa iptal edin." }}
              />
            )}

            {v.gecikme_gun > 0 && v.ceza != null && (
              <div role="status" className="flex gap-3 rounded-xl border border-uyari/40 bg-uyari-zemin p-3 text-sm">
                <TriangleAlert aria-hidden="true" className="mt-0.5 size-5 shrink-0 text-uyari-metin" />
                <p>
                  <span className="font-semibold">{v.gecikme_gun} gün gecikme.</span> Ceza önizlemesi (fn_gecikme_cezasi, Kural 6: günlük ücretin %150&apos;si):{" "}
                  <span className="font-semibold tabular">{para(v.ceza)}</span>. Alınacak toplam:{" "}
                  <span className="font-semibold tabular">{para(v.toplam_ucret + v.ceza)}</span> (önceki ödemeler düşülür).
                </p>
              </div>
            )}

            <input type="hidden" {...form.register("kiralamaId")} />
            <Alan id="iade-km" etiket="İade kilometresi" hata={hatalar.iadeKm?.message} aciklama={`En az ${sayi(enAzKm)} km (Kural 8: km azalamaz)`}>
              <Input
                id="iade-km"
                type="number"
                inputMode="numeric"
                min={enAzKm}
                step={1}
                placeholder={String(enAzKm)}
                aria-invalid={Boolean(hatalar.iadeKm)}
                aria-describedby={hatalar.iadeKm ? "iade-km-hata" : "iade-km-aciklama"}
                {...form.register("iadeKm")}
              />
            </Alan>

            <fieldset>
              <legend className="text-sm font-medium">Ödeme yöntemi</legend>
              <div className="mt-1.5 grid grid-cols-3 gap-2">
                {ODEME_YONTEMLERI.map((y) => (
                  <label
                    key={y}
                    className="flex min-h-10 cursor-pointer items-center justify-center gap-2 rounded-lg border border-input bg-card px-2 text-sm font-medium transition-colors has-[:checked]:border-kiremit has-[:checked]:bg-accent has-[:checked]:text-accent-foreground has-[:focus-visible]:ring-3 has-[:focus-visible]:ring-ring/50"
                  >
                    <input type="radio" value={y} className="sr-only" {...form.register("odemeYontemi")} />
                    {ODEME_ETIKETLERI[y]}
                  </label>
                ))}
              </div>
            </fieldset>

            {yontem === "kredi_karti" && (
              <Alan id="kart-son4" etiket="Kartın son 4 hanesi" hata={hatalar.kartSon4?.message}>
                <Input
                  id="kart-son4"
                  inputMode="numeric"
                  autoComplete="off"
                  maxLength={4}
                  placeholder="1234"
                  className="w-32 font-mono"
                  aria-invalid={Boolean(hatalar.kartSon4)}
                  aria-describedby={hatalar.kartSon4 ? "kart-son4-hata" : undefined}
                  {...form.register("kartSon4")}
                />
              </Alan>
            )}

            {hata && <HataKutusu hata={hata} />}
          </>
        )}
      </div>

      <DialogFooter className="mt-6">
        <Button type="button" variant="outline" onClick={kapat} disabled={bekliyor}>
          Vazgeç
        </Button>
        <Button type="submit" disabled={!v || !v.basladi || bekliyor} className="gap-1.5">
          {bekliyor && <Loader2 aria-hidden="true" className="animate-spin" />}
          {bekliyor ? "İade alınıyor…" : "İadeyi onayla"}
        </Button>
      </DialogFooter>
    </form>
  );
}
