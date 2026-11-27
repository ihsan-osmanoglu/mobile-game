# Oyun Tasarım Dokümanı (GDD) — 2D Açık Dünya Sıra Tabanlı RPG (MVP)

**Versiyon:** 0.0.1

## 1. Genel Bakış ve Vizyon

* **Tür:** 2D Açık Dünya, Sıra Tabanlı (Turn-Based) RPG

* **Platform:** Android

* **Oyun Modu (MVP):** Tek Kişilik (Single-Player), yerel kayıt (Local Save) tabanlı.

* **Gelecek Vizyonu:** Tüm veri ve sahne mimarisi ileride sunuculu **Multiplayer** (ve istenirse gerçek zamanlı / MOBA benzeri aksiyon mekaniklerine) geçişe uygun şekilde kurgulanacaktır.

* **Maksimum Seviye:** 80 Level

## 2. Dünya, Harita ve Keşif Yapısı

* **Kontrol:** Ekranda dokunulan/tıklanan noktaya hareket eden 2D karakter kontrolü (DragonFable tarzı).

* **Sahne (Zone) Mimarisi:** Tek parça devasa harita yerine, mobil performansı korumak ve ileride sunucu yükünü bölmek amacıyla birbirine kapılarla/geçitlerle bağlı **orta ölçekli sahneler** kullanılır.

  * **Ana Şehir (5 Sahne):**

    1. Şehir Meydanı (Ana doğuş ve toplanma noktası)

    2. Demirci ve Pazar Sokağı

    3. Eğitim / Skill Ustaları Alanı

    4. Batı Kapısı (Düşük-Orta seviye avlanma bölgelerine çıkış)

    5. Doğu Kapısı (Orta-Yüksek seviye avlanma bölgelerine çıkış)

  * **Avlanma Bölgeleri (Açık Dünya):** Şehir dışında canavar seviyelerine göre ayrılmış harita sahneleri (1–15 Lwl, 15–30 Lwl ... 70–80 Lwl).

* **Yenilgi / Ölüm Kuralı:** Savaşta canı sıfırlanan karakter eşya veya XP kaybetmeden doğrudan **Şehir Meydanı**'nda doğar.

## 3. Karakterler ve Gelişim Sistemi

### 3.1. Karakter Kadrosu (Hibrit Model)

* **MVP Başlangıcı:** Kendine özgü ismi, hikayesi ve uzmanlık alanı olan **4–6 derin karakter** ile başlanır.

* **Büyüme Planı:** Oyun oturduktan sonra güncelleme/sezon mantığıyla yeni karakterler eklenebilir.

### 3.2. Temel Statlar (4 Ana Stat)

Level atladıkça kazanılan stat puanları şu 4 temel özelliğe dağıtılır *(isimler oyun evrenine göre özelleştirilecektir)*:

1. **Güç Statı (STR muadili):** Düz vuruş hasarını ve fiziksel saldırı gücünü artırır.

2. **Zeka/Bilgelik Statı (INT muadili):** Maksimum Mana kapasitesini ve büyü hasarını artırır.

3. **Dayanıklılık Statı (VIT muadili):** Maksimum Can (HP) miktarını artırır.

4. **Savunma/Refleks Statı:** Blok değerini ve savunma direncini artırır.
   *(Not: Hız statı MVP aşamasında yoktur; ileride multiplayer veya farklı savaş modlarına geçilirse eklenecektir.)*

### 3.3. Geniş Skill Ağacı ve Kuşanma (Loadout)

* **Skill Ağacı:** Her karakterin **2–3 ana daldan oluşan (toplam 40–50 yeteneklik) geniş bir skill ağacı** vardır.

* **Aktif Kuşanma Sınırı:** Açılan yetenekler arasından savaşa girerken **en fazla 10 tanesi** aktif skill barına seçilir.

## 4. Canavarlar ve Açık Dünya Etkileşimi

* **Seviye ve Grup Yapısı:** Şehir dışındaki canavarların kendi levelleri vardır. Savaşlar **1'e 1** olabileceği gibi **grup halinde** dolaşan canavarlarla çoklu savaş şeklinde de gerçekleşebilir.

* **Yapay Zeka Davranışları (2 Tür):**

  * **Sakin (Pasif) Canavarlar:** Oyuncuya saldırmazlar; oyuncu gidip tıkladığında savaş başlar.

  * **Agresif Canavarlar:** Oyuncu görüş/agro menziline girdiğinde fark edip üzerine yürür ve savaşı başlatır.

## 5. Savaş Sistemi ve Mekanikleri

* **Geçiş ve Arayüz (UI):** Açık dünyada ekran sadedir. Savaşa girildiğinde sıra tabanlı savaş ekranı açılır ve alt kısımda **10 skill + Düz Vuruş + Blok + İksir** barı görünür.

* **Sıra (Turn) Mantığı:**

  * Savaşı **ilk başlatan (saldıran)** taraf ilk hamleyi yapar.

  * Oyuncu ve sahnedeki tüm düşmanlar hamlesini tamamladığında **1 tur** bitmiş sayılır.

* **Kaynak ve Temel Aksiyonlar:**

  * **Mana ve Yenilenme:** Yetenekler Mana harcar. Her turda karakter belirli bir miktar **Mana yeniler**.

  * **Bedelsiz Aksiyonlar:** **Düz Vuruş** ve **Blok** aksiyonları **0 Mana** harcar.

  * **İksirler:** Savaş esnasında Can (HP) ve Mana yenilemek için iksir kullanılabilir.

* **Hasar ve Hedef Türleri:**

  * **Fiziksel Hasar** ve **Büyü Hasarı** ayrımı bulunur.

  * Yetenekler **Tek Hedefli (Single Target)** veya **Alan Etkili (AoE)** olabilir.

## 6. Eşya, Görünüm, Envanter ve Demirci Ekonomisi

### 6.1. Ekipman Yuvaları ve Görünüm (Modular Rig)

Kuşanılan zırh ve silahlar **karakterin üzerinde anlık olarak görünür**. Toplam ekipman yuvaları şunlardır:

* **Zırh ve Giyim (8 Slot):**

  * 1 × Kask

  * 1 × Gövde Zırhı

  * 1 × Pantolon

  * 1 × Ayakkabı

  * 2 × Omuzluk (Sağ ve Sol)

  * 2 × Kol Zırhı / Bileklik (Sağ ve Sol)

* **Silah Yuvaları (2 Slot):**

  * Sağ El ve Sol El (İki adet tek el silah takılabilir veya **Çift El (Two-Handed)** silahlar iki yuvayı birden kaplar).

* **Aksesuar Yuvaları (15 Slot):**

  * **5 × Kolye** yuvası

  * **10 × Yüzük** yuvası

### 6.2. Çanta (Envanter) ve Stack Sistemi

* Karakterin sınırlı bir çanta kapasitesi vardır.

* Aynı tür eşyalar boyut sınıflarına göre üst üste istiflenir (stack):

  * **Küçük Eşyalar:** En fazla **25** adet üst üste biner.

  * **Orta Eşyalar:** En fazla **15** adet üst üste biner.

  * **Büyük Eşyalar:** En fazla **5** adet üst üste biner.

### 6.3. Demirci ve Geliştirme Mekanikleri

* **+ Basma (Upgrade):** Eşyaların seviyesini yükseltme. Belirli bir seviyeden sonra **başarısızlık / yanma veya seviye düşme riski** vardır.

* **Özellik Basma (Efsunlama):** Eşyalara ekstra bonus statlar ekleme.

* **Kolye Birleştirme:** Demircide kolyeleri birleştirerek daha güçlü kolyeler elde etme.

### 6.4. Ekonomi ve Ganimet Döngüsü

* Altın, ekipman, + basma taşları ve özellik basma materyalleri **canavar droplarından**, **NPC görevlerinden** ve **tüccarlara eşya satışından** elde edilir.

## 7. Teknik Altyapı ve Kayıt

* **Kayıt Sistemi (MVP):** Karakter seviyesi, statlar, skill ağacı, çanta, kuşanılan eşyalar ve dünya ilerlemesi telefonun yerel hafızasında (Local Save) saklanır.

* **Geliştirme Önceliği (v0.1 Prototip Sırası):**

  1. Tıklayarak hareket eden karakter ve 5 sahneli şehir geçişleri.

  2. Parçalı karakter giydirme (Modular Rig) ve 25/15/5 stack mantıklı envanter.

  3. Sıra tabanlı savaş motoru (Fiziksel/Büyü hasarı, Düz vuruş, Blok, Mana yenilenmesi, 10 skill barı).

  4. Açık dünya sakin/agresif canavar yapay zekası ve ganimet düşürme.

  5. Demirci (+ basma riski, özellik basma, kolye birleştirme) ve 80 level skill ağacı.
