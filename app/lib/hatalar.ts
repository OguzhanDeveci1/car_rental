// =============================================================
// Merkezi hata eşlemesi: PostgreSQL hata kodu → kullanıcı mesajı
//
// Procedure'ler (sql/06) RAISE EXCEPTION ile Türkçe, anlaşılır mesajlar ve
// ERRCODE verir; bu mesajlar olduğu gibi gösterilir, kod yalnızca başlığı ve
// görünümü belirler. PostgreSQL'in kendi (İngilizce) hataları ise
// (permission denied, kısıt ihlali) Türkçe açıklamaya çevrilir; ham mesaj
// "teknik ayrıntı" olarak saklanır (güvenlik gösteriminde de kullanılır).
//
// Bu dosya tarayıcıya gönderilebilir: yalnızca tipler ve saf fonksiyonlar.
// =============================================================

export type HataTuru =
  | "yetki" // 42501: veritabanı yetkisi yok ya da şube kuralı (Kural 7)
  | "cakisma" // 23P01: tarih çakışması (Kural 1)
  | "kural" // 23514: iş kuralı / CHECK (Kural 2, 4, 8 ...)
  | "gecersiz" // 22xxx: geçersiz ya da eksik parametre
  | "bulunamadi" // P0002
  | "durum" // 55000: kayıt bu işlem için uygun durumda değil
  | "tekrar" // 23505: benzersizlik
  | "baglanti" // bağlantı / zaman aşımı
  | "bilinmeyen";

export interface KullaniciHatasi {
  tur: HataTuru;
  baslik: string;
  mesaj: string;
  ipucu?: string;
  /** SQLSTATE (örn. 42501) */
  kod?: string;
  /** Veritabanından gelen ham mesaj (gösterim ve hata ayıklama için) */
  teknik?: string;
}

/** Sunucu eylemlerinin (Server Action) ortak dönüş tipi. */
export type EylemSonucu<T = undefined> =
  | { ok: true; veri: T; bildirimler: string[] }
  | { ok: false; hata: KullaniciHatasi };

interface PgHatasi {
  code?: string;
  message?: string;
  hint?: string;
  detail?: string;
  where?: string;
  constraint?: string;
  table?: string;
}

function pgHatasiMi(e: unknown): e is PgHatasi & Error {
  return e instanceof Error && typeof (e as PgHatasi).code === "string";
}

/** Kısıt adı → Türkçe açıklama (sql/02). Procedure'ler bu kuralları
 *  önceden kontrol eder; bu eşleme, kontrolü atlayan bir durumda
 *  (örn. yarış koşulu) kısıtın kendisi devreye girerse kullanılır. */
const KISIT_MESAJLARI: Record<string, string> = {
  ex_kiralama_arac_tarih_cakismasi: "Araç seçilen tarihlerde başka bir kiralamaya ayrılmış (Kural 1).",
  chk_kiralama_sure: "Kiralama süresi en az 1, en fazla 90 gün olmalıdır (Kural 4).",
  chk_kiralama_iade_km: "İade kilometresi başlangıç kilometresinden az olamaz (Kural 8).",
  chk_kiralama_baslangic_km: "Başlangıç kilometresi negatif olamaz.",
  chk_kiralama_iade_tarihi: "İade tarihi başlangıç tarihinden önce olamaz.",
  chk_kiralama_tamamlandi_iade: "Tamamlanan kiralamanın iade tarihi ve kilometresi olmalıdır.",
  chk_kiralama_iptal_nedeni: "İptal nedeni yalnızca iptal edilen kiralamalarda girilir.",
  chk_kiralama_gunluk_ucret_pozitif: "Günlük ücret sıfırdan büyük olmalıdır (Kural 10).",
  chk_odeme_kart_son4: "Kredi kartı ödemesinde kartın son 4 hanesi girilmelidir.",
  chk_odeme_tutar_pozitif: "Ödeme tutarı sıfırdan büyük olmalıdır.",
  chk_odeme_yontem: "Ödeme yöntemi nakit, kredi kartı ya da havale olmalıdır.",
  chk_musteri_ehliyet_yasi: "Ehliyet, müşteri 18 yaşına girmeden alınmış görünüyor.",
  uq_arac_plaka: "Bu plaka başka bir araçta kayıtlı.",
  uq_musteri_tc_no: "Bu TC kimlik numarası başka bir müşteride kayıtlı.",
  uq_musteri_email: "Bu e-posta başka bir müşteride kayıtlı.",
  uq_musteri_ehliyet_no: "Bu ehliyet numarası başka bir müşteride kayıtlı.",
};

/** "permission denied for table musteri" → nesne türü ve adı */
function yetkiNesnesi(mesaj: string): string | null {
  const m = /permission denied for (table|view|materialized view|function|procedure|schema|sequence|column) ([\w."]+)/i.exec(mesaj);
  if (!m) return null;
  const turler: Record<string, string> = {
    table: "tablosu",
    view: "view'ı",
    "materialized view": "materialized view'ı",
    function: "fonksiyonu",
    procedure: "procedure'ü",
    schema: "şeması",
    sequence: "dizisi",
    column: "kolonu",
  };
  return `${m[2]} ${turler[m[1].toLowerCase()] ?? m[1]}`;
}

export function yetkiHatasiMi(e: unknown): boolean {
  return pgHatasiMi(e) && e.code === "42501";
}

/** Herhangi bir hatayı kullanıcıya gösterilecek biçime çevirir. */
export function hatayiCevir(e: unknown): KullaniciHatasi {
  if (!pgHatasiMi(e)) {
    const ag = e as { code?: string; message?: string } | null;
    if (ag && typeof ag === "object" && ["ECONNREFUSED", "ENOTFOUND", "ETIMEDOUT", "ECONNRESET"].includes(ag.code ?? "")) {
      return {
        tur: "baglanti",
        baslik: "Veritabanına ulaşılamıyor",
        mesaj: "Veritabanı sunucusu yanıt vermiyor. Docker'ın çalıştığını ve `docker compose up -d` komutunun verildiğini kontrol edin.",
        teknik: ag.message,
      };
    }
    return {
      tur: "bilinmeyen",
      baslik: "Beklenmeyen bir hata oluştu",
      mesaj: "İşlem tamamlanamadı. Sayfayı yenileyip tekrar deneyin.",
      teknik: e instanceof Error ? e.message : String(e),
    };
  }

  const kod = e.code ?? "";
  const ham = e.message ?? "";
  // Procedure içinden gelen RAISE EXCEPTION mesajları Türkçedir ve doğrudan gösterilir.
  const procedureMesaji = /PL\/pgSQL function sp_|PL\/pgSQL function fn_/.test(e.where ?? "") || !/^[\x00-\x7F]*$/.test(ham);
  const ortak = { kod, teknik: ham, ipucu: e.hint };

  switch (kod) {
    case "42501": {
      if (procedureMesaji) {
        return { tur: "yetki", baslik: "Bu işlem için yetkiniz yok", mesaj: ham, ...ortak };
      }
      const nesne = yetkiNesnesi(ham);
      return {
        tur: "yetki",
        baslik: "Erişim yetkiniz yok",
        mesaj: nesne
          ? `Veritabanı, rolünüzün ${nesne} üzerinde yetkisi olmadığı için isteği reddetti.`
          : "Veritabanı, rolünüzün bu işlem için yetkisi olmadığı için isteği reddetti.",
        ...ortak,
      };
    }
    case "23P01":
      return {
        tur: "cakisma",
        baslik: "Tarih çakışması",
        mesaj: procedureMesaji ? ham : KISIT_MESAJLARI[e.constraint ?? ""] ?? "Araç seçilen tarihlerde dolu.",
        ...ortak,
      };
    case "23514":
      return {
        tur: "kural",
        baslik: "İş kuralına uymuyor",
        mesaj: procedureMesaji ? ham : KISIT_MESAJLARI[e.constraint ?? ""] ?? "Girilen değer bir veri kuralına uymuyor.",
        ...ortak,
      };
    case "23505":
      return {
        tur: "tekrar",
        baslik: "Kayıt zaten var",
        mesaj: KISIT_MESAJLARI[e.constraint ?? ""] ?? "Aynı değere sahip başka bir kayıt var.",
        ...ortak,
      };
    case "22004":
    case "22023":
    case "23502":
    case "22P02":
    case "22007":
    case "22008":
      return {
        tur: "gecersiz",
        baslik: "Eksik ya da geçersiz bilgi",
        mesaj: procedureMesaji ? ham : "Girilen değerlerden biri geçersiz.",
        ...ortak,
      };
    case "P0002":
      return { tur: "bulunamadi", baslik: "Kayıt bulunamadı", mesaj: procedureMesaji ? ham : "İstenen kayıt bulunamadı.", ...ortak };
    case "55000":
      return {
        tur: "durum",
        baslik: "İşlem şu anda yapılamaz",
        mesaj: procedureMesaji ? ham : "Kayıt bu işlem için uygun durumda değil.",
        ...ortak,
      };
    case "57014":
      return { tur: "baglanti", baslik: "Sorgu zaman aşımına uğradı", mesaj: "Sorgu 15 saniyede tamamlanamadı. Tekrar deneyin.", ...ortak };
    case "28P01":
    case "28000":
      return {
        tur: "baglanti",
        baslik: "Veritabanı girişi başarısız",
        mesaj: "app_kullanici ile bağlanılamadı. Proje kökündeki .env dosyasında POSTGRES_HOST / POSTGRES_PORT'un Docker'daki veritabanını gösterdiğini ve DEMO_SIFRE'nin kurulumda kullanılanla aynı olduğunu kontrol edin.",
        ...ortak,
      };
    case "3D000":
    case "57P01":
    case "57P03":
      return { tur: "baglanti", baslik: "Veritabanına ulaşılamıyor", mesaj: "Veritabanı şu anda kullanılamıyor.", ...ortak };
    default:
      return {
        tur: "bilinmeyen",
        baslik: "Veritabanı hatası",
        mesaj: procedureMesaji ? ham : "İşlem veritabanı tarafından reddedildi.",
        ...ortak,
      };
  }
}
