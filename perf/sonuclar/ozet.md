# Ölçüm özeti

Otomatik üretildi: `perf/olcum.sh` · 2026-12-08 18:07 · her sorgu 5 kez, ortanca Execution Time.
Buffer = kök düğümün okuduğu 8 kB'lık sayfa sayısı (shared hit + read).

| Sorgu | Önce (ms) | Sonra (ms) | Hızlanma | Önce buffer | Sonra buffer | Önce tarama | Sonra tarama |
|---|---:|---:|---:|---:|---:|---|---|
| `a_musait_arac` | 0.186 | 0.190 | 1.0x | 21 | 21 | Index Scan using ex_kiralama_arac_tarih_cakismasi on kiralama; Seq Scan on arac; Seq Scan on marka; Seq Scan on model | Index Scan using ex_kiralama_arac_tarih_cakismasi on kiralama; Seq Scan on arac; Seq Scan on marka; Seq Scan on model |
| `b_musteri_gecmisi` | 90.499 | 0.322 | 281.1x | 13924 | 188 | Index Scan using pk_arac on arac; Index Scan using uq_musteri_tc_no on musteri; Seq Scan on kiralama; Seq Scan on marka; Seq Scan on model; Seq Scan on odeme | Bitmap Heap Scan on kiralama; Bitmap Index Scan on ix_kiralama_musteri_id; Index Scan using ix_odeme_kiralama_id on odeme; Index Scan using pk_arac on arac; Index Scan using pk_model on model; Index Scan using uq_musteri_tc_no on musteri; Seq Scan on marka |
| `c_arac_kiralamalari` | 7.564 | 0.472 | 16.0x | 676 | 310 | Seq Scan on arac; Seq Scan on kiralama | Bitmap Heap Scan on kiralama; Bitmap Index Scan on ix_kiralama_arac_baslangic; Seq Scan on arac |
| `d_geciken_iadeler` | 42.937 | 36.234 | 1.2x | 890 | 236 | Seq Scan on arac; Seq Scan on kiralama; Seq Scan on marka; Seq Scan on model; Seq Scan on musteri; Seq Scan on sube | Index Scan using ix_kiralama_bitis_aktif on kiralama; Seq Scan on arac; Seq Scan on marka; Seq Scan on model; Seq Scan on musteri; Seq Scan on sube |
| `e1_aylik_gelir_view` | 93.711 | 94.394 | 1.0x | 1107 | 1107 | Seq Scan on arac; Seq Scan on kiralama; Seq Scan on sube | Seq Scan on arac; Seq Scan on kiralama; Seq Scan on sube |
| `e2_aylik_gelir_mv` | 0.093 | 0.086 | 1.1x | 3 | 3 | Seq Scan on mv_sube_aylik_gelir | Seq Scan on mv_sube_aylik_gelir |
| `f_son30_odeme` | 11.111 | 0.853 | 13.0x | 574 | 751 | Seq Scan on odeme | Index Scan using ix_odeme_odeme_zamani on odeme |
| `w1_odeme_ekleme` | 174.390 | 363.396 | 0.5x | 80705 | 160947 | Index Scan using pk_odeme on odeme | Index Scan using pk_odeme on odeme |
| `w2_kiralama_ekleme` | 488.411 | 603.308 | 0.8x | 81409 | 201427 | Index Scan using pk_kiralama on kiralama | Index Scan using pk_kiralama on kiralama |

## Index boyutları

| Index | Tablo | Boyut |
|---|---|---:|
| `ix_arac_model_id`|arac|16 kB |
| `ix_arac_sube_id`|arac|16 kB |
| `ix_arac_sube_model_musait`|arac|16 kB |
| `ix_bakim_arac_id`|bakim|40 kB |
| `ix_kiralama_arac_baslangic`|kiralama|2208 kB |
| `ix_kiralama_bitis_aktif`|kiralama|16 kB |
| `ix_kiralama_musteri_id`|kiralama|1032 kB |
| `ix_kiralama_personel_id`|kiralama|712 kB |
| `ix_odeme_kiralama_id`|odeme|1816 kB |
| `ix_odeme_odeme_zamani`|odeme|1896 kB |
