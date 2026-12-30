# Yetki testleri — özet

Otomatik üretildi: `tests/yetki_testleri.sh` · 2026-12-30 02:59 · **60 / 60 OK**

Her kullanıcı kendi adı ve şifresiyle bağlandı. Ayrıntılı çıktılar: `tests/sonuclar/yetki_testleri.txt`.

| Kullanıcı | Test | Beklenen | Gelen (ilk satır / hata) | Sonuç |
|---|---|---|---|---|
| `personel_ist` | musteri tablosu doğrudan | RED | permission denied for table musteri | OK |
| `personel_ist` | v_musteri_maskeli: maskeli veri | IZIN | 1\|394******22\|0535 *** 57 45\|f***1@example.com\|*** | OK |
| `personel_ist` | v_aktif_kiralamalar: yalnızca İstanbul (şube 1) | IZIN | subeler=1 kayit=38 | OK |
| `personel_ist` | v_musait_araclar: yalnızca şube 1 | IZIN | subeler=1 kayit=18 | OK |
| `personel_ist` | kiralama tablosu (RLS): yalnızca şube 1 | IZIN | subeler=1 kayit=15071 | OK |
| `personel_ist` | arac tablosu (RLS): yalnızca şube 1 | IZIN | subeler=1 kayit=60 | OK |
| `personel_ist` | personel: izinsiz kolon (db_kullanici) | RED | permission denied for table personel | OK |
| `personel_ist` | odeme tablosu | RED | permission denied for table odeme | OK |
| `personel_ist` | kiralama'ya doğrudan INSERT | RED | permission denied for table kiralama | OK |
| `personel_ist` | kendi şubesinde kiralama (procedure) | IZIN | 50573 | OK |
| `personel_ist` | Ankara aracını kiralama | RED | Personel yalnızca kendi şubesindeki araçları kiralayabilir: 06 JHH 666 plakalı araç başka bir şubeye a | OK |
| `personel_ist` | başka personel adına kiralama | RED | Başka bir personel adına kiralama oluşturamazsınız. | OK |
| `personel_ist` | Ankara kiralamasını RLS ile görme | IZIN | 0 | OK |
| `personel_ist` | Ankara kiralamasını iade (procedure RLS'i atlar, kendi kontrolü reddeder) | RED | Kiralama #49339 başka bir şubeye ait; yalnızca kendi şubenizin kiralamalarında işlem yapabilirsiniz. | OK |
| `personel_ist` | musteri'ye doğrudan INSERT | RED | permission denied for table musteri | OK |
| `personel_ist` | müşteri ekleme (procedure) | IZIN | 10008 | OK |
| `personel_ank` | v_aktif_kiralamalar: yalnızca Ankara (şube 2) | IZIN | subeler=2 kayit=22 | OK |
| `personel_ank` | kiralama tablosu (RLS): yalnızca şube 2 | IZIN | subeler=2 kayit=10151 | OK |
| `personel_ank` | musteri tablosu doğrudan | RED | permission denied for table musteri | OK |
| `personel_ank` | Ankara kiralamasını görme | IZIN | 1 | OK |
| `muhasebe1` | odeme tablosu | IZIN | odeme=66893 toplam=315809334.00 | OK |
| `muhasebe1` | v_odeme_ozeti | IZIN | 1\|İzmir Alsancak Şubesi\|490.00\|490.00\|0.00 | OK |
| `muhasebe1` | mv_sube_aylik_gelir | IZIN | 222 | OK |
| `muhasebe1` | musteri tablosu doğrudan | RED | permission denied for table musteri | OK |
| `muhasebe1` | v_musteri_maskeli (yetki yok) | RED | permission denied for view v_musteri_maskeli | OK |
| `muhasebe1` | fn_maskele_tc (yetki yok; v_odeme_ozeti'ye gerekmiyor) | RED | permission denied for function fn_maskele_tc | OK |
| `muhasebe1` | kiralama: izinli kolonlar, tüm şubeler | IZIN | kayit=50563 toplam=325978964.00 | OK |
| `muhasebe1` | kiralama: izinsiz kolon (musteri_id) | RED | permission denied for table kiralama | OK |
| `muhasebe1` | kiralama: SELECT * | RED | permission denied for table kiralama | OK |
| `muhasebe1` | v_aktif_kiralamalar (yetki yok) | RED | permission denied for view v_aktif_kiralamalar | OK |
| `muhasebe1` | kiralama procedure'ü (yetki yok) | RED | permission denied for procedure sp_kiralama_olustur | OK |
| `muhasebe1` | müşteri ekleme procedure'ü (yetki yok) | RED | permission denied for procedure sp_musteri_ekle | OK |
| `yonetici1` | musteri: ham TC no görünür | IZIN | 39482092722\|0535 989 57 45\|fatma.simsek1@example.com | OK |
| `yonetici1` | v_aktif_kiralamalar: tüm şubeler | IZIN | subeler=1,2,3,4,5,6 kayit=122 | OK |
| `yonetici1` | kiralama: tüm kayıtlar | IZIN | 50563 | OK |
| `yonetici1` | REFRESH MATERIALIZED VIEW CONCURRENTLY (PG17 MAINTAIN) | IZIN | tamam | OK |
| `yonetici1` | Ankara kiralamasını iade (yönetici tüm şubeler) | IZIN | iade=tamam | OK |
| `app_kullanici` | kiralama'ya doğrudan INSERT | RED | permission denied for table kiralama | OK |
| `app_kullanici` | arac'ta doğrudan UPDATE | RED | permission denied for table arac | OK |
| `app_kullanici` | odeme'den doğrudan DELETE | RED | permission denied for table odeme | OK |
| `app_kullanici` | musteri tablosu doğrudan | RED | permission denied for table musteri | OK |
| `app_kullanici` | CALL sp_kiralama_olustur | IZIN | 50574 | OK |
| `app_kullanici` | v_musteri_maskeli | IZIN | 394******22 | OK |
| `app_kullanici` | v_aktif_kiralamalar: tüm şubeler | IZIN | subeler=1,2,3,4,5,6 kayit=122 | OK |
| `app_kullanici` | personel_id'yi db_kullanici eşleşmesiyle bulma (ön yüz) | IZIN | 3 | OK |
| `app_kullanici` | SET ROLE postgres (izinsiz rol) | RED | permission denied to set role "postgres" | OK |
| `app_kullanici` | →personel_ist: v_aktif_kiralamalar yalnızca şube 1 | IZIN | subeler=1 kayit=38 | OK |
| `app_kullanici` | →personel_ank: v_aktif_kiralamalar yalnızca şube 2 | IZIN | subeler=2 kayit=22 | OK |
| `app_kullanici` | →personel_ist: musteri tablosu | RED | permission denied for table musteri | OK |
| `app_kullanici` | →personel_ist: kendi şubesinde kiralama (procedure) | IZIN | 50575 | OK |
| `app_kullanici` | →personel_ist: Ankara aracını kiralama | RED | Personel yalnızca kendi şubesindeki araçları kiralayabilir: 06 JHH 666 plakalı araç başka bir şubeye a | OK |
| `app_kullanici` | →personel_ist: başka personel adına kiralama | RED | Başka bir personel adına kiralama oluşturamazsınız. | OK |
| `app_kullanici` | →personel_ist: Ankara kiralamasını iade | RED | Kiralama #49339 başka bir şubeye ait; yalnızca kendi şubenizin kiralamalarında işlem yapabilirsiniz. | OK |
| `app_kullanici` | →muhasebe1: v_aktif_kiralamalar (yetki yok) | RED | permission denied for view v_aktif_kiralamalar | OK |
| `app_kullanici` | →muhasebe1: kiralama procedure'ü (yetki yok) | RED | permission denied for procedure sp_kiralama_olustur | OK |
| `app_kullanici` | →personel_ist: müşteri ekleme, eklenen kayıt maskeli | IZIN | 10009 | OK |
| `app_kullanici` | →muhasebe1: müşteri ekleme (yetki yok) | RED | permission denied for procedure sp_musteri_ekle | OK |
| `app_kullanici` | →yonetici1: musteri ham TC no | IZIN | 39482092722 | OK |
| `app_kullanici` | →yonetici1: Ankara kiralamasını iade | IZIN | iade=tamam | OK |
| `personel_ist` | SET ROLE personel_ank (başka kullanıcıya geçiş) | RED | permission denied to set role "personel_ank" | OK |

**Gösterim:** `v_aktif_kiralamalar` için security_invoker kapatıldığında (sahibinin yetkisiyle çalışan view)
personel_ist'in gördüğü şubeler: `1,2,3,4,5,6` — view sahibi süper kullanıcı olduğu için RLS atlanır.
