"use client";

import { useState, useTransition } from "react";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import type { z } from "zod";
import { toast } from "sonner";
import { Loader2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Textarea } from "@/components/ui/textarea";
import { Alan } from "@/components/ortak/form-alanlari";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { kiralamaIptalEylemi } from "@/app/(uygulama)/kiralama/actions";
import { tarih } from "@/lib/bicim";
import type { KullaniciHatasi } from "@/lib/hatalar";
import { iptalSemasi, type IptalGirdisi } from "@/lib/semalar";

/** "İptal et" onayı: CALL sp_kiralama_iptal (yalnızca başlamamış kiralamalar). */
export function IptalPenceresi({
  kiralama,
  acik,
  kapat,
}: {
  kiralama: { kiralama_id: number; plaka: string; baslangic: string; bitis: string; musteri_ad_soyad: string };
  acik: boolean;
  kapat: () => void;
}) {
  const [hata, setHata] = useState<KullaniciHatasi | null>(null);
  const [bekliyor, baslat] = useTransition();
  const form = useForm<z.input<typeof iptalSemasi>, unknown, IptalGirdisi>({ resolver: zodResolver(iptalSemasi), defaultValues: { kiralamaId: kiralama.kiralama_id, neden: "" } });

  const gonder = form.handleSubmit((girdi) => {
    setHata(null);
    baslat(async () => {
      const s = await kiralamaIptalEylemi(girdi);
      if (!s.ok) {
        setHata(s.hata);
        toast.error(s.hata.baslik, { description: s.hata.mesaj });
        return;
      }
      // Procedure NOTICE'u zaten "Kiralama #N iptal edildi (…)" der; başlıkla tekrarlanmasın.
      const ayrinti = s.bildirimler.join(" ").replace(/^Kiralama #\d+ iptal edildi\s*/, "").replace(/^\((.*)\)\.?$/, "$1");
      toast.success(`Kiralama #${kiralama.kiralama_id} iptal edildi`, { description: ayrinti || undefined });
      form.reset();
      kapat();
    });
  });

  return (
    <Dialog
      open={acik}
      onOpenChange={(a) => {
        if (!a) {
          setHata(null);
          kapat();
        }
      }}
    >
      <DialogContent className="sm:max-w-md">
        <form onSubmit={gonder} noValidate>
          <DialogHeader>
            <DialogTitle className="font-heading text-xl">Kiralama #{kiralama.kiralama_id} iptal edilsin mi?</DialogTitle>
            <DialogDescription>
              {kiralama.plaka} · {kiralama.musteri_ad_soyad} · {tarih(kiralama.baslangic)} – {tarih(kiralama.bitis)}. Bu işlem geri alınamaz.
            </DialogDescription>
          </DialogHeader>
          <div className="mt-4 grid gap-4">
            <Alan id="iptal-neden" etiket="İptal nedeni" hata={form.formState.errors.neden?.message}>
              <Textarea
                id="iptal-neden"
                rows={3}
                maxLength={255}
                placeholder="Örn. Müşteri planını değiştirdi"
                aria-invalid={Boolean(form.formState.errors.neden)}
                aria-describedby={form.formState.errors.neden ? "iptal-neden-hata" : undefined}
                {...form.register("neden")}
              />
            </Alan>
            {hata && <HataKutusu hata={hata} />}
          </div>
          <DialogFooter className="mt-6">
            <Button type="button" variant="outline" onClick={kapat} disabled={bekliyor}>
              Vazgeç
            </Button>
            <Button type="submit" variant="destructive" disabled={bekliyor} className="gap-1.5">
              {bekliyor && <Loader2 aria-hidden="true" className="animate-spin" />}
              {bekliyor ? "İptal ediliyor…" : "Kiralamayı iptal et"}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
