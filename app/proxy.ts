import { NextResponse, type NextRequest } from "next/server";
import { OTURUM_COOKIE, oturumDegeriniCoz } from "@/lib/auth/imza";

// Giriş yapılmamışsa /giris'e yönlendirir (iyimser kontrol).
// Asıl yetki kontrolü veritabanındadır; her sayfa ve sunucu eylemi oturumu
// ayrıca doğrular (lib/auth/oturum.ts).
export function proxy(istek: NextRequest) {
  const kullanici = oturumDegeriniCoz(istek.cookies.get(OTURUM_COOKIE)?.value);
  const { pathname, search } = istek.nextUrl;

  if (pathname === "/giris") {
    return kullanici ? NextResponse.redirect(new URL("/panel", istek.url)) : NextResponse.next();
  }
  if (!kullanici) {
    const hedef = new URL("/giris", istek.url);
    if (pathname !== "/") hedef.searchParams.set("sonra", pathname + search);
    return NextResponse.redirect(hedef);
  }
  return NextResponse.next();
}

export const config = {
  // Statik dosyalar, görseller ve favicon hariç her şey.
  matcher: ["/((?!_next/static|_next/image|favicon.ico|.*\.(?:svg|png|jpg|ico|webp)$).*)"],
};
