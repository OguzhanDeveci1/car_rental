import {
  CarFront,
  ChartColumnBig,
  ClipboardList,
  Clock,
  FilePlus2,
  LayoutDashboard,
  ShieldCheck,
  Users,
  Wrench,
  type LucideIcon,
} from "lucide-react";
import type { UygulamaRolu } from "@/lib/auth/kullanicilar";

// Menü öğeleri ve hangi rollere GÖSTERİLDİKLERİ.
// Bu yalnızca arayüz düzenidir; asıl güvenlik veritabanındadır. Gizlenen bir
// sayfaya URL ile gidilirse veritabanı "permission denied" döndürür ve sayfa
// "erişim yetkiniz yok" ekranını gösterir.

export interface MenuOgesi {
  href: string;
  etiket: string;
  ikon: LucideIcon;
  roller: UygulamaRolu[];
  /** Menüde ayrı bir grupta gösterilir */
  grup: "islemler" | "takip" | "rapor";
}

const HEPSI: UygulamaRolu[] = ["yonetici", "sube_personeli", "muhasebe"];
const OPERASYON: UygulamaRolu[] = ["yonetici", "sube_personeli"];

export const MENU: MenuOgesi[] = [
  { href: "/panel", etiket: "Gösterge paneli", ikon: LayoutDashboard, roller: HEPSI, grup: "islemler" },
  { href: "/araclar", etiket: "Müsait araçlar", ikon: CarFront, roller: OPERASYON, grup: "islemler" },
  { href: "/kiralama/yeni", etiket: "Yeni kiralama", ikon: FilePlus2, roller: OPERASYON, grup: "islemler" },
  { href: "/kiralamalar", etiket: "Aktif kiralamalar", ikon: ClipboardList, roller: OPERASYON, grup: "islemler" },
  { href: "/geciken-iadeler", etiket: "Geciken iadeler", ikon: Clock, roller: OPERASYON, grup: "takip" },
  { href: "/bakim", etiket: "Bakım takibi", ikon: Wrench, roller: OPERASYON, grup: "takip" },
  { href: "/musteriler", etiket: "Müşteriler", ikon: Users, roller: OPERASYON, grup: "takip" },
  { href: "/raporlar", etiket: "Raporlar", ikon: ChartColumnBig, roller: ["yonetici", "muhasebe"], grup: "rapor" },
  { href: "/guvenlik-demo", etiket: "Güvenlik gösterimi", ikon: ShieldCheck, roller: HEPSI, grup: "rapor" },
];

export const GRUP_BASLIKLARI: Record<MenuOgesi["grup"], string> = {
  islemler: "İşlemler",
  takip: "Takip",
  rapor: "Rapor ve sunum",
};

export function roleGoreMenu(rol: UygulamaRolu): MenuOgesi[] {
  return MENU.filter((o) => o.roller.includes(rol));
}
