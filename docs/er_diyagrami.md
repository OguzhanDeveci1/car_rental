# ER Diyagramı — Araç Kiralama Sistemi

Bu diyagram GitHub'da Mermaid ile otomatik çizilir. Aynı şemanın tam hali `er_diyagrami.dbml` dosyasındadır. O dosyada `varchar(n)`, `numeric(10,2)` gibi tam tipler ve NULL kuralları yer alır. Mermaid parantezli tipleri desteklemediği için aşağıda tipler sadeleştirilmiştir.

**Kısaltmalar:** **PK** birincil anahtar, **FK** yabancı anahtar, **UK** tekil (UNIQUE) alan.

```mermaid
erDiagram
    sube ||--o{ personel : "çalıştırır"
    sube ||--o{ arac : "barındırır"
    marka ||--o{ model : "üretir"
    model ||--o{ arac : "örneğidir"
    arac ||--o{ kiralama : "kiralanır"
    musteri ||--o{ kiralama : "yapar"
    personel ||--o{ kiralama : "işlemi yapar"
    kiralama ||--o{ odeme : "ödenir"
    arac ||--o{ bakim : "bakım görür"

    sube {
        integer sube_id PK
        varchar ad UK
        varchar il
        varchar adres
        varchar telefon
    }
    personel {
        integer personel_id PK
        integer sube_id FK
        varchar ad
        varchar soyad
        varchar rol "yonetici, personel, muhasebe"
        varchar db_kullanici UK "NULL olabilir"
        date ise_giris_tarihi
    }
    marka {
        integer marka_id PK
        varchar ad UK
    }
    model {
        integer model_id PK
        integer marka_id FK "UK (marka_id, ad)"
        varchar ad "UK (marka_id, ad)"
        varchar yakit_tipi "benzin, dizel, hibrit, elektrik"
        varchar vites "manuel, otomatik"
        varchar segment "ekonomi, orta, premium, suv"
    }
    arac {
        integer arac_id PK
        integer model_id FK
        integer sube_id FK
        varchar plaka UK
        smallint model_yili
        varchar renk
        integer km
        numeric gunluk_ucret
        varchar durum "musait, kirada, bakimda, pasif"
    }
    musteri {
        integer musteri_id PK
        char tc_no UK
        varchar ad
        varchar soyad
        date dogum_tarihi
        varchar telefon
        varchar email UK "NULL olabilir"
        varchar ehliyet_no UK
        date ehliyet_tarihi
        date kayit_tarihi
    }
    kiralama {
        integer kiralama_id PK
        integer arac_id FK
        integer musteri_id FK
        integer personel_id FK
        date baslangic
        date bitis
        date iade_tarihi "NULL olabilir"
        integer baslangic_km
        integer iade_km "NULL olabilir"
        numeric gunluk_ucret "tarihsel fiyat"
        numeric toplam_ucret
        numeric ceza_tutari
        varchar durum "aktif, tamamlandi, iptal"
        varchar iptal_nedeni "NULL olabilir"
        timestamptz olusturma_zamani
    }
    odeme {
        integer odeme_id PK
        integer kiralama_id FK
        numeric tutar
        timestamptz odeme_zamani
        varchar yontem "nakit, kredi_karti, havale"
        char kart_son4 "NULL olabilir"
    }
    bakim {
        integer bakim_id PK
        integer arac_id FK
        date bakim_tarihi
        integer bakim_km
        text aciklama
        numeric maliyet
    }
```

## İlişkiler

Diyagramdaki `||--o{` gösterimi şu anlama gelir: sol taraf tam olarak bir, sağ taraf sıfır veya daha fazla. Bütün ilişkiler 1-N'dir. FK kolonlarının hepsi NOT NULL olduğu için çok tarafındaki her kaydın mutlaka bir sahibi vardır.

| İlişki | Kardinalite | Açıklama |
|--------|-------------|----------|
| sube — personel | 1-N | Bir şubede birden çok personel çalışır, her personel tek bir şubeye bağlıdır. |
| sube — arac | 1-N | Bir şubede birden çok araç bulunur, her araç tek bir şubeye aittir. |
| marka — model | 1-N | Bir markanın birden çok modeli olur, her model tek bir markaya aittir. |
| model — arac | 1-N | Bir modelden birden çok araç bulunabilir, her araç tek bir modelin örneğidir. |
| arac — kiralama | 1-N | Bir araç farklı zamanlarda birçok kez kiralanabilir, her kiralama tek bir araca aittir. |
| musteri — kiralama | 1-N | Bir müşteri birden çok kiralama yapabilir, her kiralama tek bir müşteriye aittir. |
| personel — kiralama | 1-N | Bir personel birden çok kiralama işlemi yapabilir, her kiralamayı tek bir personel kaydeder. |
| kiralama — odeme | 1-N | Bir kiralamanın birden çok (parçalı) ödemesi olabilir, her ödeme tek bir kiralamaya aittir. |
| arac — bakim | 1-N | Bir araç ömrü boyunca birçok kez bakıma girebilir, her bakım kaydı tek bir araca aittir. |

**Örtük M-N ilişkiler:** Müşteri ile araç arasındaki ilişki çoka çoktur: bir müşteri birçok araç kiralayabilir, bir araç birçok müşteriye kiralanabilir. Bu ilişki `kiralama` tablosuyla çözülür. `kiralama` yalnızca bir bağlantı tablosu değildir; tarih, km, ücret ve durum gibi kendi niteliklerini taşıyan bağımsız bir varlıktır. Personel ile müşteri arasındaki ilişki de aynı tablo üzerinden kurulur.

## Anahtar ve bütünlük stratejisi

- **Vekil (surrogate) anahtarlar:** Her tablonun PK'si `<tablo>_id INTEGER GENERATED ALWAYS AS IDENTITY` biçimindedir. Bu anahtarlar anlamsızdır ve hiç değişmez. Plaka ya da TC kimlik numarası gibi değerler değişebilir veya yanlış girilebilir; bu durumda FK'ler etkilenmez. `ALWAYS` seçeneği, PK değerinin elle verilmesini de engeller.
- **Doğal anahtarlar:** Plaka, TC kimlik no, ehliyet no, e-posta, marka adı, şube adı, (marka, model adı) ve personelin veritabanı kullanıcı adı birer aday anahtardır. Hepsi UNIQUE kısıtıyla korunur, böylece aynı gerçek dünya nesnesi iki kez kaydedilemez.
- **Yabancı anahtarlar:** Bütün FK'ler isimlidir (`fk_` öneki) ve `ON DELETE RESTRICT` kullanır.
  - Kiralama, ödeme ve bakım kayıtları finansal ve tarihsel kayıtlardır; zincirleme silinmemeleri gerekir.
  - Bu yüzden kayıtlar fiziksel olarak silinmez. Araçlar `durum = 'pasif'` yapılır, kiralamalar `durum = 'iptal'` yapılır.
  - PK'ler değişmediği için `ON UPDATE` kuralına gerek yoktur (varsayılan `NO ACTION`).
- **Alan bütünlüğü:** İzin verilen değer kümeleri, pozitif tutarlar, tarih ve km sıraları `CHECK` ile korunur. Zorunlu alanlar `NOT NULL` ile işaretlenir, varsayılan değerler `DEFAULT` ile verilir. Ayrıntılar için `is_kurallari.md` dosyasına bakın.
