import { oturumKullanicisi } from "@/lib/auth/oturum";
import { rolIleOku } from "@/lib/sorgular/oku";
import { tumAylikGelir } from "@/lib/sorgular/raporlar";

// GET /raporlar/csv — mv_sube_aylik_gelir'in tamamı, kullanıcının rolüyle.
// Excel'in Türkçe ayarlarında doğru açılsın diye: UTF-8 BOM, ";" ayırıcı,
// ondalık ayırıcı virgül.

const alan = (v: string | number) => {
  const s = typeof v === "number" ? String(v).replace(".", ",") : v;
  return /[";\n]/.test(s) ? `"${s.replaceAll('"', '""')}"` : s;
};

export async function GET() {
  const kullanici = await oturumKullanicisi();
  if (!kullanici) return new Response("Oturum yok.", { status: 401 });

  const okuma = await rolIleOku(kullanici, tumAylikGelir);
  if (okuma.durum === "yetkisiz") return new Response(`Yetki yok: ${okuma.hata.teknik ?? okuma.hata.mesaj}`, { status: 403 });
  if (okuma.durum === "hata") return new Response(okuma.hata.mesaj, { status: 500 });

  const basliklar = ["sube_id", "sube_adi", "ay", "kiralama_sayisi", "toplam_gelir", "ort_kiralama_suresi", "ort_gunluk_ucret"];
  const satirlar = okuma.veri.map((r) =>
    [r.sube_id, r.sube_adi, r.ay.slice(0, 7), r.kiralama_sayisi, r.toplam_gelir, r.ort_kiralama_suresi, r.ort_gunluk_ucret].map(alan).join(";"),
  );
  const govde = "﻿" + [basliklar.join(";"), ...satirlar].join("\r\n") + "\r\n";
  return new Response(govde, {
    headers: {
      "Content-Type": "text/csv; charset=utf-8",
      "Content-Disposition": `attachment; filename="sube_aylik_gelir.csv"`,
      "Cache-Control": "no-store",
    },
  });
}
