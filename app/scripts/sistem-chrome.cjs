// Playwright'ın kendi Chromium'u yerine bilgisayarda kurulu Chrome'u kullanır
// (disk alanı kısıtlı: Chromium indirmesi ~450 MB). Ekran denetimi ve
// ekran görüntüsü betikleri şöyle çalıştırılır:
//   node --require ./scripts/sistem-chrome.cjs <betik>
// Kanal PW_KANAL ile değiştirilebilir (chrome | msedge).
const { chromium } = require("playwright");
const asilLaunch = chromium.launch.bind(chromium);
chromium.launch = (secenekler = {}) => asilLaunch({ channel: process.env.PW_KANAL || "chrome", ...secenekler });
