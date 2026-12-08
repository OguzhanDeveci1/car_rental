import Link from "next/link";
import { LockKeyhole } from "lucide-react";
import { Button } from "@/components/ui/button";
import type { KullaniciHatasi } from "@/lib/hatalar";
import { KodBlogu } from "./kod-blogu";

/**
 * "Bu sayfaya erişim yetkiniz yok" ekranı. Menüde gizlenen bir sayfaya
 * URL ile gidildiğinde veritabanının döndürdüğü gerçek hata da gösterilir:
 * engelleyen ön yüz değil, veritabanıdır.
 */
export function YetkiYok({ hata, kullanici }: { hata: KullaniciHatasi; kullanici: string }) {
  return (
    <section
      role="alert"
      aria-labelledby="yetki-yok-baslik"
      className="mx-auto mt-6 max-w-2xl rounded-2xl border border-border bg-card p-6 shadow-sicak sm:p-10"
    >
      <span aria-hidden="true" className="grid size-14 place-items-center rounded-2xl bg-hata-zemin text-hata">
        <LockKeyhole className="size-7" />
      </span>
      <h1 id="yetki-yok-baslik" className="mt-5 text-2xl font-semibold sm:text-3xl">
        Bu sayfaya erişim yetkiniz yok
      </h1>
      <p className="mt-2 text-muted-foreground">
        <span className="font-mono text-foreground" translate="no">
          {kullanici}
        </span>{" "}
        rolüyle bu sayfanın verisi okunamadı. {hata.mesaj}
      </p>
      {hata.teknik && (
        <KodBlogu tur="hata" baslik={`Veritabanının yanıtı${hata.kod ? ` · SQLSTATE ${hata.kod}` : ""}`} className="mt-5">
          {`ERROR:  ${hata.teknik}`}
        </KodBlogu>
      )}
      <p className="mt-4 text-sm text-muted-foreground">
        Menüde gizlenen sayfalar yalnızca bir kolaylıktır; asıl engel veritabanındaki GRANT, maskeleme ve RLS kurallarıdır.
      </p>
      <div className="mt-6 flex flex-wrap gap-2">
        <Button asChild>
          <Link href="/panel">Gösterge paneline dön</Link>
        </Button>
        <Button asChild variant="outline">
          <Link href="/giris">Başka bir kullanıcıyla gir</Link>
        </Button>
      </div>
    </section>
  );
}
