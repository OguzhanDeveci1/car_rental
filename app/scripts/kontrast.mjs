// WCAG 2 kontrast oranı hesaplayıcı (tema renklerini doğrulamak için).
// Kullanım: node scripts/kontrast.mjs "#ön:#zemin:etiket" ...
// AA: normal metin ≥ 4.5, büyük metin ve arayüz kenarları ≥ 3.
const L = (h) => {
  const c = [1, 3, 5]
    .map((i) => parseInt(h.slice(i, i + 2), 16) / 255)
    .map((v) => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
  return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
};
const oran = (a, b) => {
  const [x, y] = [L(a), L(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
};
let hata = 0;
for (const [on, zemin, etiket = ""] of process.argv.slice(2).map((s) => s.split(":"))) {
  const v = oran(on, zemin);
  const sinif = v >= 4.5 ? "AA" : v >= 3 ? "AA-büyük" : "KALIR";
  if (sinif === "KALIR") hata++;
  console.log(`${v.toFixed(2).padStart(5)}  ${sinif.padEnd(8)}  ${on} / ${zemin}  ${etiket}`);
}
process.exit(hata ? 1 : 0);
