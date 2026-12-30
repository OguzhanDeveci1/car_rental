"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { toast } from "sonner";
import { Loader2, UserPlus } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle, DialogTrigger } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Alan } from "@/components/ortak/form-alanlari";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { musteriEkleEylemi } from "@/app/(uygulama)/musteriler/actions";
import type { KullaniciHatasi } from "@/lib/hatalar";
import { musteriSemasi, type MusteriGirdisi } from "@/lib/semalar";
import type { MaskeliMusteri } from "@/lib/sorgular/musteriler";

type Eklendi = (musteri: MaskeliMusteri) => void;

/**
 * "Yeni müşteri" düğmesi ve formu: CALL sp_musteri_ekle.
 * `eklendi` verilirse (kiralama sihirbazı) kayıt ona iletilir; verilmezse
 * müşterinin detay sayfasına gidilir.
 */
export function YeniMusteri({ bugun, eklendi, variant }: { bugun: string; eklendi?: Eklendi; variant?: "outline" }) {
  const [acik, setAcik] = useState(false);
  const [bekliyor, setBekliyor] = useState(false);
  return (
    // Kayıt sürerken pencere kapanmaz; sonuç kullanıcıya mutlaka gösterilir.
    <Dialog open={acik} onOpenChange={(a) => !bekliyor && setAcik(a)}>
      <DialogTrigger asChild>
        <Button variant={variant} className="gap-1.5">
          <UserPlus aria-hidden="true" />
          Yeni müşteri
        </Button>
      </DialogTrigger>
      <DialogContent className="max-h-[calc(100dvh-2rem)] overflow-y-auto sm:max-w-lg">
        <YeniMusteriFormu bugun={bugun} eklendi={eklendi} kapat={() => setAcik(false)} bekliyorDegisti={setBekliyor} />
      </DialogContent>
    </Dialog>
  );
}

function YeniMusteriFormu({
  bugun,
  eklendi,
  kapat,
  bekliyorDegisti,
}: {
  bugun: string;
  eklendi?: Eklendi;
  kapat: () => void;
  bekliyorDegisti: (b: boolean) => void;
}) {
  const router = useRouter();
  const [hata, setHata] = useState<KullaniciHatasi | null>(null);
  const [bekliyor, baslat] = useTransition();
  const form = useForm<MusteriGirdisi>({
    resolver: zodResolver(musteriSemasi),
    defaultValues: { tcNo: "", ad: "", soyad: "", dogumTarihi: "", telefon: "", email: "", ehliyetNo: "", ehliyetTarihi: "" },
  });

  const gonder = form.handleSubmit((girdi) => {
    setHata(null);
    bekliyorDegisti(true);
    baslat(async () => {
      try {
        const s = await musteriEkleEylemi(girdi);
        if (!s.ok) {
          setHata(s.hata);
          return;
        }
        // İlk NOTICE kaydı özetler; varsa ikincisi Kural 2 bilgisidir.
        const kural2 = s.bildirimler.find((b) => b.startsWith("Kural 2"));
        toast.success(`Müşteri #${s.veri.musteri_id} kaydedildi`, { description: `${girdi.ad} ${girdi.soyad}` });
        if (kural2) toast.warning("Müşteri henüz araç kiralayamaz", { description: kural2, duration: 10_000 });
        kapat();
        if (eklendi) eklendi(s.veri);
        else router.push(`/musteriler?${new URLSearchParams({ q: `${girdi.ad} ${girdi.soyad}`, id: String(s.veri.musteri_id) })}#detay`);
      } catch {
        setHata({ tur: "baglanti", baslik: "Sunucuya ulaşılamadı", mesaj: "Kaydın oluşup oluşmadığını listeden kontrol edip tekrar deneyin." });
      } finally {
        bekliyorDegisti(false);
      }
    });
  });

  const alan = (ad: keyof MusteriGirdisi, aciklama = false) => {
    const h = form.formState.errors[ad];
    return {
      id: `musteri-${ad}`,
      autoComplete: "off",
      "aria-invalid": Boolean(h),
      "aria-describedby": h ? `musteri-${ad}-hata` : aciklama ? `musteri-${ad}-aciklama` : undefined,
      ...form.register(ad),
    };
  };
  const mesaj = (ad: keyof MusteriGirdisi) => form.formState.errors[ad]?.message;

  return (
    <form
      onSubmit={(e) => {
        // Pencere portal ile çizilse de React olayları üst bileşenlere taşır:
        // durdurulmazsa kiralama sihirbazının formu da gönderilir.
        e.stopPropagation();
        void gonder(e);
      }}
      noValidate
    >
      <DialogHeader>
        <DialogTitle className="font-heading text-xl">Yeni müşteri</DialogTitle>
        <DialogDescription>Kayıt sp_musteri_ekle procedure&apos;ü ile eklenir; kimlik ve iletişim bilgileri listede maskeli görünür.</DialogDescription>
      </DialogHeader>
      <div className="mt-4 grid gap-4 sm:grid-cols-2">
        <Alan id="musteri-ad" etiket="Ad" hata={mesaj("ad")}>
          <Input maxLength={50} {...alan("ad")} />
        </Alan>
        <Alan id="musteri-soyad" etiket="Soyad" hata={mesaj("soyad")}>
          <Input maxLength={50} {...alan("soyad")} />
        </Alan>
        <Alan id="musteri-tcNo" etiket="TC kimlik no" hata={mesaj("tcNo")} aciklama="11 hane">
          <Input inputMode="numeric" maxLength={11} {...alan("tcNo", true)} />
        </Alan>
        <Alan id="musteri-dogumTarihi" etiket="Doğum tarihi" hata={mesaj("dogumTarihi")}>
          <Input type="date" max={bugun} {...alan("dogumTarihi")} />
        </Alan>
        <Alan id="musteri-telefon" etiket="Telefon" hata={mesaj("telefon")} aciklama="Örn. 0532 123 45 67">
          <Input type="tel" maxLength={20} {...alan("telefon", true)} />
        </Alan>
        <Alan id="musteri-email" etiket="E-posta (isteğe bağlı)" hata={mesaj("email")}>
          <Input type="email" maxLength={150} spellCheck={false} {...alan("email")} />
        </Alan>
        <Alan id="musteri-ehliyetNo" etiket="Ehliyet no" hata={mesaj("ehliyetNo")}>
          <Input maxLength={20} spellCheck={false} {...alan("ehliyetNo")} />
        </Alan>
        <Alan id="musteri-ehliyetTarihi" etiket="Ehliyet tarihi" hata={mesaj("ehliyetTarihi")}>
          <Input type="date" max={bugun} {...alan("ehliyetTarihi")} />
        </Alan>
        {hata && (
          <div className="sm:col-span-2">
            <HataKutusu hata={hata} />
          </div>
        )}
      </div>
      <DialogFooter className="mt-6">
        <Button type="button" variant="outline" onClick={kapat} disabled={bekliyor}>
          Vazgeç
        </Button>
        <Button type="submit" disabled={bekliyor} className="gap-1.5">
          {bekliyor && <Loader2 aria-hidden="true" className="animate-spin" />}
          {bekliyor ? "Kaydediliyor…" : "Müşteriyi kaydet"}
        </Button>
      </DialogFooter>
    </form>
  );
}
