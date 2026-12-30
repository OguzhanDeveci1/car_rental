import type { Metadata } from "next";
import Link from "next/link";
import { BadgeCheck, CircleSlash, LockKeyhole, Search, UserRound, UsersRound } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { BosDurum } from "@/components/ortak/bos-durum";
import { HataKutusu } from "@/components/ortak/hata-kutusu";
import { KodBlogu } from "@/components/ortak/kod-blogu";
import { YeniMusteri } from "@/components/musteriler/yeni-musteri";
import { SayfaBasligi } from "@/components/ortak/sayfa-basligi";
import { segmentEtiketi } from "@/components/ortak/segment-rozeti";
import { YetkiYok } from "@/components/ortak/yetki-yok";
import { oturumuZorunluKil } from "@/lib/auth/oturum";
import { bugunISO, para, sayi, tarih } from "@/lib/bicim";
import type { Okuma } from "@/lib/sorgular/oku";
import { rolIleOku } from "@/lib/sorgular/oku";
import {
  hamMusteri,
  maskeliMusteri,
  maskeliMusteriAra,
  musteriGecmisi,
  musteriSayisi,
  type HamMusteri,
  type MaskeliMusteri,
  type MusteriGecmisi,
} from "@/lib/sorgular/musteriler";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Müşteriler" };

const LISTE_SINIRI = 50;

export default async function MusterilerSayfasi({ searchParams }: PageProps<"/musteriler">) {
  const oturum = await oturumuZorunluKil();
  const p = await searchParams;
  const q = typeof p.q === "string" ? p.q.slice(0, 60) : "";
  const seciliId = typeof p.id === "string" && /^\d{1,9}$/.test(p.id) ? Number(p.id) : null;
  const yonetici = oturum.rol === "yonetici";

  const liste = await rolIleOku(oturum.kullanici, async (t) => ({
    musteriler: await maskeliMusteriAra(t, q, LISTE_SINIRI),
    toplam: await musteriSayisi(t),
  }));
  // muhasebe1: v_musteri_maskeli'de yetki yok → veritabanının reddi gösterilir.
  if (liste.durum === "yetkisiz") return <YetkiYok hata={liste.hata} kullanici={oturum.kullanici} />;

  // Detay paneli: her kaynak ayrı işlemde okunur; biri reddedilirse diğerleri etkilenmez.
  const [detay, gecmis, ham] = seciliId
    ? await Promise.all([
        rolIleOku(oturum.kullanici, (t) => maskeliMusteri(t, seciliId)),
        rolIleOku(oturum.kullanici, (t) => musteriGecmisi(t, seciliId)),
        yonetici ? rolIleOku(oturum.kullanici, (t) => hamMusteri(t, seciliId)) : Promise.resolve(null),
      ])
    : [null, null, null];

  const baglanti = (id: number) => `/musteriler?${new URLSearchParams({ ...(q ? { q } : {}), id: String(id) })}#detay`;

  return (
    <>
      <SayfaBasligi
        baslik="Müşteriler"
        aciklama={
          yonetici
            ? "Liste maskeli view'dan gelir. Yönetici, detayda maskesiz kaydı da görebilir (musteri tablosunda SELECT yetkisi yalnızca rol_yonetici'de)."
            : "Kimlik ve iletişim bilgileri maskelidir. Şube personelinin musteri tablosuna doğrudan erişimi yoktur; yalnızca v_musteri_maskeli view'ını okuyabilir."
        }
        nesneler={["v_musteri_maskeli", "v_musteri_kiralama_gecmisi", "fn_maskele_tc", "fn_maskele_telefon", "fn_maskele_email", "sp_musteri_ekle", ...(yonetici ? ["musteri"] : [])]}
        eylem={<YeniMusteri bugun={bugunISO()} />}
      />

      <div className="grid gap-6 lg:grid-cols-[minmax(0,26rem)_minmax(0,1fr)]">
        <section aria-labelledby="liste-baslik" className="min-w-0 rounded-xl border border-border bg-card shadow-sicak">
          <div className="border-b border-border p-4">
            <h2 id="liste-baslik" className="font-sans text-sm font-semibold">
              Müşteri ara
            </h2>
            <form method="get" action="/musteriler" role="search" className="mt-2 flex gap-2">
              <div className="relative min-w-0 flex-1">
                <label htmlFor="musteri-q" className="sr-only">
                  Ad ya da soyad
                </label>
                <Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-taupe" />
                <Input key={q} id="musteri-q" name="q" type="search" defaultValue={q} placeholder="Ad ya da soyad…" autoComplete="off" spellCheck={false} className="pl-9" />
              </div>
              <Button type="submit">Ara</Button>
            </form>
            {liste.durum === "tamam" && (
              <p className="mt-2 text-xs text-muted-foreground" aria-live="polite">
                {q
                  ? `"${q}" için ${sayi(liste.veri.musteriler.length)}${liste.veri.musteriler.length === LISTE_SINIRI ? "+" : ""} sonuç`
                  : `${sayi(liste.veri.toplam)} müşteriden ilk ${LISTE_SINIRI} (soyada göre)`}
              </p>
            )}
          </div>
          {liste.durum === "hata" ? (
            <HataKutusu hata={liste.hata} className="m-4" />
          ) : liste.veri.musteriler.length === 0 ? (
            <div className="p-4">
              <BosDurum ikon={UsersRound} baslik="Eşleşen müşteri yok" aciklama="Adın ya da soyadın bir kısmını yazmayı deneyin." />
            </div>
          ) : (
            <ul className="max-h-[36rem] divide-y divide-border overflow-y-auto overscroll-contain">
              {liste.veri.musteriler.map((m) => (
                <li key={m.musteri_id}>
                  <Link
                    href={baglanti(m.musteri_id)}
                    aria-current={seciliId === m.musteri_id ? "true" : undefined}
                    className={cn(
                      "flex items-center gap-3 px-4 py-2.5 transition-colors hover:bg-muted/60",
                      seciliId === m.musteri_id && "bg-accent/70 hover:bg-accent/70",
                    )}
                  >
                    <span className="min-w-0 flex-1">
                      <span className="block truncate text-sm font-medium">
                        {m.ad} {m.soyad}
                      </span>
                      <span className="block truncate font-mono text-xs text-muted-foreground" translate="no">
                        {m.tc_no_maskeli} · {m.telefon_maskeli}
                      </span>
                    </span>
                    {!m.kiralayabilir && (
                      <span className="shrink-0 rounded-full bg-uyari-zemin px-2 py-0.5 text-[0.7rem] font-semibold text-uyari-metin">Şart dışı</span>
                    )}
                  </Link>
                </li>
              ))}
            </ul>
          )}
        </section>

        <section id="detay" aria-labelledby="detay-baslik" className="min-w-0 scroll-mt-24">
          {!seciliId || !detay ? (
            <div className="rounded-xl border border-dashed border-kum bg-card/60 p-8">
              <BosDurum ikon={UserRound} baslik="Bir müşteri seçin" aciklama="Soldaki listeden bir müşteri seçtiğinizde maskeli bilgileri ve kiralama geçmişi burada görünür." />
            </div>
          ) : detay.durum !== "tamam" ? (
            <HataKutusu hata={detay.hata} />
          ) : !detay.veri ? (
            <HataKutusu hata={{ tur: "bulunamadi", baslik: "Müşteri bulunamadı", mesaj: `#${seciliId} numaralı müşteri kaydı yok.` }} />
          ) : (
            <MusteriDetayi m={detay.veri} gecmis={gecmis} ham={ham} />
          )}
        </section>
      </div>
    </>
  );
}

function MusteriDetayi({
  m,
  gecmis,
  ham,
}: {
  m: MaskeliMusteri;
  gecmis: Okuma<MusteriGecmisi | null> | null;
  ham: Okuma<HamMusteri | null> | null;
}) {
  return (
    <div className="grid gap-6">
      <article className="rounded-xl border border-border bg-card p-5 shadow-sicak">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p className="font-mono text-xs text-muted-foreground">Müşteri #{m.musteri_id}</p>
            <h2 id="detay-baslik" className="text-2xl font-semibold">
              {m.ad} {m.soyad}
            </h2>
          </div>
          {m.kiralayabilir ? (
            <span className="inline-flex items-center gap-1 rounded-full bg-basari-zemin px-2.5 py-1 text-xs font-semibold text-basari-metin">
              <BadgeCheck aria-hidden="true" className="size-3.5" />
              Kiralayabilir
            </span>
          ) : (
            <span className="inline-flex items-center gap-1 rounded-full bg-uyari-zemin px-2.5 py-1 text-xs font-semibold text-uyari-metin">
              <CircleSlash aria-hidden="true" className="size-3.5" />
              Yaş / ehliyet şartı sağlanmıyor (Kural 2)
            </span>
          )}
        </div>
        <dl className="mt-5 grid gap-x-6 gap-y-4 sm:grid-cols-2">
          <Bilgi etiket="TC kimlik no" deger={m.tc_no_maskeli} mono />
          <Bilgi etiket="Telefon" deger={m.telefon_maskeli} mono />
          <Bilgi etiket="E-posta" deger={m.email_maskeli ?? "—"} mono />
          <Bilgi etiket="Ehliyet no" deger={m.ehliyet_no} mono />
          <Bilgi etiket="Yaş" deger={`${m.yas}`} />
          <Bilgi etiket="Ehliyet süresi" deger={`${m.ehliyet_yili} yıl`} />
          <Bilgi etiket="Kayıt tarihi" deger={tarih(m.kayit_tarihi)} />
        </dl>
      </article>

      <article aria-labelledby="gecmis-baslik" className="rounded-xl border border-border bg-card p-5 shadow-sicak">
        <h3 id="gecmis-baslik" className="text-lg font-semibold">
          Kiralama geçmişi
        </h3>
        <p className="font-mono text-xs text-muted-foreground" translate="no">
          v_musteri_kiralama_gecmisi
        </p>
        {gecmis?.durum === "yetkisiz" ? (
          <div className="mt-4 rounded-lg border border-dashed border-kum p-4">
            <p className="flex items-center gap-2 text-sm font-medium">
              <LockKeyhole aria-hidden="true" className="size-4 text-taupe" />
              Rolünüzün bu view&apos;a erişimi yok
            </p>
            <p className="mt-1 text-sm text-muted-foreground">
              Bu view sahibinin yetkisiyle çalışır ve RLS&apos;i atlar (tüm şubelerin kiralamalarını sayar); bu yüzden yalnızca tüm şubeleri görmeye yetkili rollere açıktır.
            </p>
            {gecmis.hata.teknik && <KodBlogu tur="hata" baslik={`Veritabanının yanıtı · SQLSTATE ${gecmis.hata.kod}`} className="mt-3">{gecmis.hata.teknik}</KodBlogu>}
          </div>
        ) : gecmis?.durum === "hata" ? (
          <HataKutusu hata={gecmis.hata} className="mt-4" />
        ) : gecmis?.durum === "tamam" && gecmis.veri ? (
          <dl className="mt-4 grid grid-cols-2 gap-4 sm:grid-cols-4">
            <Bilgi etiket="Kiralama" deger={sayi(gecmis.veri.kiralama_sayisi)} buyuk />
            <Bilgi etiket="İptal" deger={sayi(gecmis.veri.iptal_sayisi)} buyuk />
            <Bilgi etiket="Toplam harcama" deger={para(gecmis.veri.toplam_harcama)} buyuk />
            <Bilgi
              etiket="Son kiralama"
              deger={gecmis.veri.son_kiralama_tarihi ? tarih(gecmis.veri.son_kiralama_tarihi) : "—"}
              alt={gecmis.veri.en_cok_segment ? `En çok: ${segmentEtiketi(gecmis.veri.en_cok_segment)}` : undefined}
              buyuk
            />
          </dl>
        ) : (
          <p className="mt-4 text-sm text-muted-foreground">Bu müşterinin kiralama kaydı yok.</p>
        )}
      </article>

      {ham && (
        <article aria-labelledby="ham-baslik" className="rounded-xl border border-kiremit/30 bg-card p-5 shadow-sicak">
          <h3 id="ham-baslik" className="text-lg font-semibold">
            Maskesiz kayıt (yalnızca yönetici)
          </h3>
          <p className="mt-0.5 text-sm text-muted-foreground">Aynı müşteri, musteri tablosundan doğrudan okunur. Başka bir rol bu sorguyu çalıştırırsa veritabanı reddeder.</p>
          <KodBlogu baslik="Çalıştırılan sorgu (SET LOCAL ROLE yonetici1)" className="mt-3">
            {`SELECT tc_no, telefon, email, ehliyet_no, dogum_tarihi, ehliyet_tarihi\nFROM musteri\nWHERE musteri_id = $1;  -- $1 = ${m.musteri_id}`}
          </KodBlogu>
          {ham.durum === "tamam" && ham.veri ? (
            <dl className="mt-4 grid gap-x-6 gap-y-4 sm:grid-cols-2">
              <Bilgi etiket="TC kimlik no" deger={ham.veri.tc_no} mono />
              <Bilgi etiket="Telefon" deger={ham.veri.telefon} mono />
              <Bilgi etiket="E-posta" deger={ham.veri.email ?? "—"} mono />
              <Bilgi etiket="Ehliyet no" deger={ham.veri.ehliyet_no} mono />
              <Bilgi etiket="Doğum tarihi" deger={tarih(ham.veri.dogum_tarihi)} />
              <Bilgi etiket="Ehliyet tarihi" deger={tarih(ham.veri.ehliyet_tarihi)} />
            </dl>
          ) : ham.durum !== "tamam" ? (
            <HataKutusu hata={ham.hata} className="mt-4" />
          ) : null}
        </article>
      )}
    </div>
  );
}

function Bilgi({ etiket, deger, mono, buyuk, alt }: { etiket: string; deger: string; mono?: boolean; buyuk?: boolean; alt?: string }) {
  return (
    <div className="min-w-0">
      <dt className="text-xs font-medium tracking-wide text-muted-foreground uppercase">{etiket}</dt>
      <dd className={cn("mt-0.5 kirilabilir", mono && "font-mono text-sm", buyuk ? "text-xl font-semibold tabular" : "text-sm font-medium")} translate={mono ? "no" : undefined}>
        {deger}
      </dd>
      {alt && <p className="text-xs text-muted-foreground">{alt}</p>}
    </div>
  );
}
