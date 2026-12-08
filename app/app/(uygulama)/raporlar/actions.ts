"use server";

import { revalidatePath } from "next/cache";
import { rolIleEylem } from "@/lib/eylem";
import { yenilemeyiKaydet } from "@/lib/rapor-durumu";
import { raporuYenile } from "@/lib/sorgular/raporlar";

/**
 * "Raporu yenile": REFRESH MATERIALIZED VIEW CONCURRENTLY, kullanıcının rolüyle.
 * Düğme yalnızca yöneticiye gösterilir; asıl denetim veritabanındadır
 * (MAINTAIN yetkisi olmayan rol 42501 alır).
 */
export async function raporuYenileEylemi() {
  const baslangic = performance.now();
  const sonuc = await rolIleEylem(async (t, oturum) => {
    await raporuYenile(t);
    return oturum.kullanici;
  });
  if (sonuc.ok) {
    const sure = Math.round(performance.now() - baslangic);
    yenilemeyiKaydet(sonuc.veri, sure);
    revalidatePath("/raporlar");
    revalidatePath("/panel");
    return { ...sonuc, veri: sure };
  }
  return sonuc;
}
