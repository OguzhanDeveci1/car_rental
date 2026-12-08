import "server-only";

// PostgreSQL bir materialized view'ın en son ne zaman yenilendiğini
// kaydetmez. Bunu veritabanında tutmak yeni bir SQL nesnesi gerektirirdi;
// bu yüzden uygulama, kendi yaptığı son yenilemenin zamanını bellekte
// tutar. Sunucu yeniden başlatılınca bilgi sıfırlanır (sayfada belirtilir).

const depo = globalThis as unknown as { sonRaporYenileme?: { zaman: string; kullanici: string; sureMs: number } };

export function sonYenileme() {
  return depo.sonRaporYenileme ?? null;
}

export function yenilemeyiKaydet(kullanici: string, sureMs: number) {
  depo.sonRaporYenileme = { zaman: new Date().toISOString(), kullanici, sureMs };
}
