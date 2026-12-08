"use server";

import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { OTURUM_COOKIE, OTURUM_SURESI_SN, oturumDegeriOlustur } from "@/lib/auth/imza";
import { demoKullaniciMi } from "@/lib/auth/kullanicilar";

/** Yalnızca uygulama içi yollara dönülür (açık yönlendirme olmasın). */
function guvenliHedef(deger: FormDataEntryValue | null): string {
  const yol = typeof deger === "string" ? deger : "";
  return yol.startsWith("/") && !yol.startsWith("//") && !yol.startsWith("/\\") && !yol.startsWith("/giris") ? yol : "/panel";
}

export async function girisYap(form: FormData) {
  const kullanici = form.get("kullanici");
  // Beyaz liste dışındaki her değer reddedilir.
  if (!demoKullaniciMi(kullanici)) redirect("/giris?hata=gecersiz");

  (await cookies()).set(OTURUM_COOKIE, oturumDegeriOlustur(kullanici), {
    httpOnly: true,
    sameSite: "lax",
    secure: process.env.NODE_ENV === "production",
    path: "/",
    maxAge: OTURUM_SURESI_SN,
  });
  redirect(guvenliHedef(form.get("sonra")));
}

export async function cikisYap() {
  (await cookies()).delete(OTURUM_COOKIE);
  redirect("/giris");
}
