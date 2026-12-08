import path from "node:path";
import { loadEnvConfig } from "@next/env";
import type { NextConfig } from "next";

// Bağlantı bilgileri proje kökündeki ../.env dosyasındadır (kurulum
// betikleriyle ortak). Ön yüzün ayrı bir .env'i yoktur.
// forceReload (4. parametre) gerekli: Next app/ klasörü için loadEnvConfig'i
// zaten çağırmıştır ve @next/env ikinci çağrıda önbellekteki sonucu döndürür.
loadEnvConfig(path.resolve(process.cwd(), ".."), process.env.NODE_ENV !== "production", { info: () => {}, error: console.error }, true);

const nextConfig: NextConfig = {
  // cacheComponents KAPALI: Her sayfa, giriş yapan kullanıcının veritabanı
  // rolüyle (SET LOCAL ROLE) istek anında çalışır. Rol bazlı sonuçları
  // sunucu önbelleğine almak, bir rolün verisinin başka role gösterilmesi
  // riskini taşır; ayrıca maskeleme/RLS gösteriminin her zaman canlı
  // veritabanından gelmesi istenir. (partialPrefetching cacheComponents
  // gerektirdiği için o da kapalıdır.)
  cacheComponents: false,
  poweredByHeader: false,
  turbopack: {
    // Turbopack kök dizini app/: Next, üst klasördeki (proje kökü) dosyaları
    // ayrı bir çalışma alanı sanmasın.
    root: process.cwd(),
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
