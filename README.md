# Uyku — Sleep & Recovery Tracker

Uyku süreni, uyku evrelerini ve kaliteni gösteren sakin, sıcak ve reklamsız bir uyku takipçisi. Evreler süreden ya da Uyku modundaki telefon hareketinden tahmin edilir; bir sağlık uygulamasından içe aktarılan gecelerde cihazın ölçtüğü evreler kullanılır. Flutter ile yazıldı, arayüz tamamen **Türkçe**dir. Veriler yalnızca cihazda tutulur.

<p align="center">
  <img src="docs/media/demo.gif" width="300" alt="Uygulama içi gezinti: Bugün, Trendler, Kalite, Rutin ve Kaydet ekranları" />
</p>

<p align="center">
  <a href="docs/media/demo.mp4"><b>Videoyu MP4 olarak izle</b></a>
</p>

<p align="center">
  <img src="docs/screenshots/today.png" width="200" alt="Bugün" />
  <img src="docs/screenshots/trends.png" width="200" alt="Trendler" />
  <img src="docs/screenshots/quality.png" width="200" alt="Uyku kalitesi" />
  <img src="docs/screenshots/track.png" width="200" alt="Uyku modu" />
</p>

> Görsel ve video, uygulamanın web derlemesinden 390×844 pt çerçevede çekildi. Ekranlardaki kayıtlar yalnızca bu görseller için yüklenmiş **örnek verilerdir**.
>
> **Not:** Görseller Premium dalgasından (Uyku sağlığı, Rüya sekmesi, Premium, hipnogram, Enerji planı, Koç, Gece sesleri) **önceki** sürüme aittir. O sürümde alt paneldeki 5. sekme Akşam rutiniydi; şimdi **Rüya** sekmesidir ve rutin tam ekran bir sayfadır. Yeni ekranların görselleri henüz eklenmedi.

---

## İçindekiler

- [Öne çıkanlar](#öne-çıkanlar)
- [Ekranlar](#ekranlar)
- [Açık ve koyu tema](#açık-ve-koyu-tema)
- [Özellikler ayrıntılı](#özellikler-ayrıntılı)
- [Premium, Uyku sağlığı ve Rüya](#premium-uyku-sağlığı-ve-rüya)
- [Ölçüm, enerji ve koç](#ölçüm-enerji-ve-koç)
- [Teknolojiler](#teknolojiler)
- [Mimari](#mimari)
- [Tasarım sistemi](#tasarım-sistemi)
- [Erişilebilirlik](#erişilebilirlik)
- [Kurulum ve çalıştırma](#kurulum-ve-çalıştırma)
- [Doğrulama](#doğrulama)
- [Proje kuralları](#proje-kuralları)

---

## Öne çıkanlar

- **Günlük özet**: toplam uyku, REM ve derin uyku üç iç içe animasyonlu halkada. Hedefe göre dolar ve geçen haftayla karşılaştırılır.
- **Hızlı kayıt**: yatış ve uyanış saati, uyanma hissi, uykuyu etkileyen etkenler, isteğe bağlı sabah günlüğü (dalma, uyanma, uyanık süre → uyku verimi) ve rüya günlüğü tek ekranda.
- **Trendler**: hafta, ay ve yıl görünümünde yığılı evre grafiği, hedef çizgisi, ortalama yatış ve uyanış saati.
- **Uyku kalitesi**: son 30 gecenin beş gruba dağılımı, dokunulabilir yelpaze grafikte.
- **Uyku modu**: gece boyunca açık kalan koyu ekran, telefon hareketinden dakika dakika evre tahmini (hipnogram), isteğe bağlı gece sesleri (yalnız ses seviyesi), tahmini akıllı alarm penceresi ve basılı tutarak onaylanan "Uyandım".
- **Sağlık uygulamasından içe aktarma**: Health Connect (Android) ve Apple Sağlık'tan (iOS) son 30 gecenin uyku kayıtları ve ölçülen evreler; yalnız okuma izni.
- **Akşam rutini**: hatırlatıcı, işaretlenebilir adımlar, uyku sesleri ve 4-7-8 nefes egzersizi.
- **Uyku sağlığı**: 0–100 skor, 14 gecelik uyku borcu, düzenlilik (SRI) ve sosyal jetlag; ücretsiz 6 soruluk öz-kontrol (tanı koymaz).
- **Rüya sekmesi**: rüya günlüğü (tür, duygu, arama), 77 sembollük Türkçe sözlükle yorum ve kişiye 6 soru sorup çıkarım yapan **sorulu rüya yorumu**.
- **Enerji planı**: uyku borcu ve sirkadiyen ritimden bugünün enerji eğrisi; zirve, düşüş, son kafein, şekerleme ve sakinleşme saatleri.
- **Uyku penceresi koçu**: uyku verimine göre haftalık güncellenen 6 haftalık yatakta kalma programı.
- **Premium**: ayrıntılı sağlık analizi ve öneriler, derin rüya yorumu ve içgörüleri, hipnogram ayrıntısı, enerji planı, koç, gece sesleri, CSV dışa aktarma. Mağaza bağlantısı henüz yok (fiyat açıkça işaretli placeholder).
- **Motivasyon**: seriler, 11 rozet ve haftalık rapor.
- **Gizlilik**: hesap, sunucu ve analitik yok. Her şey cihazdaki `shared_preferences` içinde JSON olarak saklanır. Mikrofonla ses **kaydedilmez**, yalnız ses seviyesi işlenir; sağlık uygulamasına hiçbir şey yazılmaz.

## Ekranlar

### Ana sekmeler

Alt paneldeki beş sekme `StatefulShellRoute` ile durumunu korur: **Bugün · Trendler · Kaydet · Kalite · Rüya**. Ortadaki bal rengi buton Kaydet ekranını açar. Rüya sekmesinin görseli henüz yok (bkz. yukarıdaki not).

| Bugün | Trendler | Kaydet | Kalite |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/today.png" width="180" alt="Bugün" /> | <img src="docs/screenshots/trends.png" width="180" alt="Trendler" /> | <img src="docs/screenshots/log.png" width="180" alt="Kaydet" /> | <img src="docs/screenshots/quality.png" width="180" alt="Uyku kalitesi" /> |
| Halka grafiği, evre kutuları, seri kartı, gece önerisi | Evre grafiği, ortalamalar, etken analizi | Saatler, his, etkenler, rüya notu | 30 gecelik yelpaze ve gruplar |

### Tam ekran sayfalar

| Uyku modu | Akşam rutini | Ayarlar | Hedefler | Haftalık rapor |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/track.png" width="150" alt="Uyku modu" /> | <img src="docs/screenshots/routine.png" width="150" alt="Akşam rutini" /> | <img src="docs/screenshots/settings.png" width="150" alt="Ayarlar" /> | <img src="docs/screenshots/goals.png" width="150" alt="Hedefler" /> | <img src="docs/screenshots/report.png" width="150" alt="Haftalık rapor" /> |

| Rozetler | Uyku sesleri | 4-7-8 nefes | Kronotip testi | Kurulum |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/badges.png" width="150" alt="Seriler ve rozetler" /> | <img src="docs/screenshots/sounds.png" width="150" alt="Uyku sesleri" /> | <img src="docs/screenshots/breathe.png" width="150" alt="4-7-8 nefes" /> | <img src="docs/screenshots/chronotype.png" width="150" alt="Kronotip testi" /> | <img src="docs/screenshots/onboarding_1.png" width="150" alt="Kurulum 1. adım" /> |

## Açık ve koyu tema

Tema sistem ayarını izler veya Ayarlar'dan elle seçilir. Koyu tema saf siyah yerine koyu espresso tonlarını kullanır. Uyku modu her zaman koyudur.

| Bugün | Trendler | Kalite | Kaydet | Rutin |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/today_dark.png" width="160" alt="Bugün, koyu tema" /> | <img src="docs/screenshots/trends_dark.png" width="160" alt="Trendler, koyu tema" /> | <img src="docs/screenshots/quality_dark.png" width="160" alt="Kalite, koyu tema" /> | <img src="docs/screenshots/log_dark.png" width="160" alt="Kaydet, koyu tema" /> | <img src="docs/screenshots/routine_dark.png" width="160" alt="Rutin, koyu tema" /> |

## Özellikler ayrıntılı

### Bugün (`/`)
- Tarih ve günün saatine göre selam. Sağ üstteki buton Ayarlar'ı açar.
- 240 pt `SleepRingChart`: dış halka toplam uyku / hedef, orta halka REM, iç halka derin uyku. Halkalar 120 ms arayla 900 ms'de dolar; uçlarında ikonlu rozetler vardır.
- REM, Derin ve Hafif için `StageMetricTile` kutuları, altında evrelerin kaynağı ("süreden / hareketten tahmini" ya da "sağlık uygulamasından") ve geçen haftaya göre fark (`DeltaBadge`).
- Sabah günlüğü girildiyse "Uyuma süresi" ve "Uyku verimi" kartı.
- Hareket ya da sağlık kaynaklı gecede **hipnogram** ("Gece boyunca evreler"); Gece sesleri açıksa ses seviyesi kartı.
- Seri kartı (yeni kazanılan rozet işaretlenir), altında Uyku sağlığı özet kartı (→ `/health`) ve sıradaki enerji zirvesi/düşüşü kartı (→ `/energy`), gecenin hedefine göre öneri ve "Akşam rutinini aç" bağlantısı. Pazar günleri haftalık rapor kartı da çıkar.
- Boş, yükleniyor ve hata durumları ayrı ekranlarla tasarlandı.

### Kaydet (`/log`)
- Yatış ve uyanış saati ±5 dk adımlarla değişir. Toplam süre anında hesaplanır.
- "Nasıl uyandın?" için 5 seçenek: Bitkin, Yorgun, Normal, Dinç, Harika.
- 7 etken: Kafein, Alkol, Geç yemek, Egzersiz, Ekran, Stres, Gürültü.
- **Sabah günlüğü (isteğe bağlı, katlanabilir)**: kaç dakikada uyudun (0–180 dk), kaç kez uyandın (0–10), toplam ne kadar uyanık kaldın (0–240 dk). Girilince toplam uyku (yatakta geçen süre − dalma − uyanık) ve uyku verimi (%) hesaplanır; kalite ve sağlık skoru bu toplam uykuyu kullanır. Hareket kaynaklı gecede alanlar hareketten önceden dolar.
- **Rüya günlüğü**: en çok 1000 karakterlik serbest not, "Rüya türü" (Normal, Berrak, Kabus, Tekrarlayan; tek seçim) ve "Rüyada ne hissettin?" (6 duygu; çoklu seçim). Hepsi kayıtla saklanır. Notu kaydedilmiş gecede "Rüyanı yorumla" bağlantısı çıkar.
- Her geceye tek kayıt düşer. Kayıt kimliği gecenin tarihidir (`2026-09-24`), aynı geceyi yeniden kaydetmek üzerine yazar. Kaydedince buton adaçayı yeşiliyle "Kaydedildi" olur.

### Trendler (`/trends`)
- Hafta / Ay / Yıl `SegmentedPill`. Çubuklar aralık değişince 380 ms'de akarak yeniden biçimlenir.
- `fl_chart` ile yığılı evre grafiği (Derin / REM / Hafif), kesikli hedef çizgisi ve seçili çubuğun ayrıntısı.
- Ortalama süre, önceki döneme göre fark, ortalama yatış ve uyanış saati.
- **Etken analizi**: son 60 gecede her etken için etkenli ve etkensiz gecelerin ortalama süresi ve iyi gece oranı karşılaştırılır. İki tarafta da en az 3 gece gerekir. Kartta "neden-sonuç değildir" notu yer alır.

### Uyku kalitesi (`/quality`)
- Son 30 gece beş gruba ayrılır: Dinlendirici, İyi, Orta, Bölünmüş, Uykusuz.
- Puan 0–100 arasıdır: süre / hedef oranı (60) + uyanma hissi (40) − olumsuz etkenler. Egzersiz küçük bir artı puan verir. 5 saatin altı "Uykusuz", bitkin uyanılan ya da alkol veya gürültü bulunan geceler "Bölünmüş" sayılır.
- `SleepQualityFanChart`: 120° yelpaze. Dokunulan dilim 8 px dışa kayar ve ipucu gösterir. Hit test açı ve yarıçapla yapılır.

### Akşam rutini (`/routine`, tam ekran)
- Bugün'deki "Akşam rutinini aç" bağlantısından ve Ayarlar → Uyku → "Akşam rutini"nden açılır.
- Yatma vakti hatırlatıcısı (yatıştan 30 dk önce yerel bildirim).
- İlerleme çubuğu ve 5 işaretlenebilir adım. Adımlar akşama göre saklanır, son 60 akşam tutulur.
- "Rahatlamana yardım" kartından Uyku sesleri ve 4-7-8 nefes açılır.

### Uyku modu (`/track`)
- 300 pt ember halka içinde büyük saat ve geçen süre. Uyku modu açıkken uygulama her açılışta bu ekrana yönlenir ve ekran açık kalır (`wakelock_plus`).
- **Hareket takibi** (varsayılan açık, Ayarlar → Uyku'dan kapatılır): telefon yatağa, yastığın yanına konur; ivmeölçer dakika başına hareket sayısını toplar. "Uyandım"da en az 60 geçerli dakika varsa dakika dakika Uyanık / Hafif / Derin / REM hipnogramı üretilir ve gece "hareketten tahmini" olarak işaretlenir; yoksa süreden tahmine düşülür. Hareket verisi 90 gece saklanır.
- **Gece sesleri** (premium, isteğe bağlı): mikrofonla yalnız ses seviyesi (dBFS) dakikalık özetlenir, ses kaydedilmez ve dosya saklanmaz. Tabanı aşan dakikalar "ses olayı", düzenli tekrar eden orta şiddetli bölümler "horlama olabilir" diye tahmini işaretlenir. Tanı değildir.
- **Akıllı alarm (tahmini)**: hafif uykuyu ölçmez. 15 dk dalma süresi ve 90 dk'lık döngüler varsayılarak alarm, uyanış − 30 dk ile uyanış arasındaki penceredeki son döngü sonuna kurulur. Pencereye döngü sonu denk gelmezse pencere sonuna kurulur.
- "Uyandım" butonu 1,2 sn basılı tutulunca onaylanır. Ekran okuyucular için ayrı bir onay eylemi vardır. Bitince "Günaydın" özeti gösterilir.

### Diğer özellikler
| Özellik | Rota | Ayrıntı |
|---|---|---|
| Kurulum | `/onboarding` | 3 adım: hedef süre (5–11 sa, 15 dk adım), `CupertinoPicker` tabanlı yatış seçici ve alarm penceresi, sağlık ve bildirim izinleri. |
| Hedefler | `/goals` | Hedef süre, hedef yatış, hafta sonu esnekliği (0 / 30 / 60 / 90 / 120 dk; cuma ve cumartesi geceleri kayar). |
| Kronotip testi | `/chronotype` | Kısaltılmış Horne–Östberg anketinden 5 soru. Sabahçı, ara tip veya akşamcı sonucu ve 15 dk'ya yuvarlanmış önerilen yatış saati. |
| Haftalık rapor | `/report` | Pazar akşamından cumartesiye 7 gece: ortalama, önceki haftayla fark, hedefe ulaşılan geceler, düzenlilik (yatış sapması), en iyi gece ve en sık etken. Pazar 09:00 bildirimi, dokununca rapor açılır. |
| Seriler ve rozetler | `/badges` | Hedefe ulaşılan ardışık geceler ve 11 rozet. Rozetler kayıtlardan hesaplanır, cihazda yalnızca "görüldü" listesi tutulur. |
| Uyku sesleri | `/sounds` | Uyku müziği, Piyano, Uyku döngüsü, Lo-fi. Döngüde çalar. 15 / 30 / 60 dk veya sürekli zamanlayıcı, sonunda 8 sn'de kısılarak durur. iOS'ta arka planda çalar. |
| 4-7-8 nefes | `/breathe` | 4 sn al, 7 sn tut, 8 sn ver; 4 tur. Bitince rutindeki nefes adımı işaretlenir. Hareket azaltma açıksa daire büyümez. |
| Enerji planı | `/energy` | Bugünün enerji eğrisi ve saat çizelgesi (premium); Bugün'deki "Sıradaki" kartı ücretsiz. Ayrıntı aşağıda. |
| Uyku penceresi koçu | `/coach` | 6 haftalık program (premium); Uyku sağlığı ekranından ve Ayarlar → Uyku'dan açılır. Ayrıntı aşağıda. |
| Bileşen galerisi | `/debug/gallery` | Yalnızca debug derlemesinde. Halka, kontrol, fan, renk ve ölçü sekmeleri. |

> **Evrelerin kaynağı her gecede yazılıdır.** Öncelik: sağlık uygulaması > hareket > sabah günlüğü > süre.
> - **Sağlık uygulaması**: giyilebilir cihazın ölçtüğü evreler (Health Connect / Apple Sağlık).
> - **Hareket**: Uyku modundaki ivmeölçer verisinden `MovementStageEstimator` ile tahmin; ölçüm değildir.
> - **Süre / sabah günlüğü**: `StageEstimator` toplam uykudan 90 dakikalık döngü modeliyle deterministik tahmin eder (derin uyku ilk döngülerde, REM son döngülerde ağır basar).
>
> Hiçbiri tıbbi ölçüm değildir; arayüz bunu açıkça belirtir.

## Premium, Uyku sağlığı ve Rüya

Bu bölümün kapsamı, formülleri ve kabul kriterleri [`ISKELET.md`](ISKELET.md), geliştirme raporu [`docs/RAPOR.md`](docs/RAPOR.md) içindedir.

### Premium (`/premium`)
- Entitlement cihazda tutulur (`PremiumRepository` → `LocalPremiumRepository`, anahtar `premium.v1`). Mağaza (RevenueCat / StoreKit / Play Billing) aynı arayüzle sonradan eklenecek.
- Fiyat yerine **"Fiyat mağaza bağlanınca gösterilecek"** yazar; release derlemede satın alma butonu pasif "Yakında"dır. Debug derlemede "Premium'u dene (geliştirici)" kilidi açar.
- Kilitli yüzeyler `PremiumGate` ile sarılır: içerik `surfaceMuted` örtüyle gizlenir, "Premium ile aç" butonu bu ekrana götürür.

| Ücretsiz | Premium |
|---|---|
| Tüm mevcut takip özellikleri | Uyku sağlığı bileşen dökümü, 30 gecelik skor grafiği, öneriler |
| Uyku sağlığı skoru, borç, düzenlilik, jetlag | Rüya yorumunun tamamı ve genel tema |
| Uyku sağlığı kontrolü | Sorulu yorumda sembol × cevap bağlantıları ve uyku verisiyle ilişki |
| Rüya günlüğü, ilk sembolün yorumu, sorulu yorum özeti | Rüya içgörüleri (sık semboller, kabus oranı) |
| Sabah günlüğü ve uyku verimi | Hipnogramda dakika dakika ayrıntı ve hareket grafiği |
| Hareket takibi ve temel hipnogram | Enerji planının tamamı |
| Sağlık uygulamasından içe aktarma | Uyku penceresi koçu |
| Bugün'deki "Sıradaki" enerji kartı | Gece sesleri |
| | CSV dışa aktarma |

### Uyku sağlığı (`/health`, `/health/check`)
- **Skor (0–100, son 14 gece, en az 3 kayıt)**: süre 40 + düzenlilik 25 + borç 20 + uyanış hissi 15. Bantlar: 85+ Çok iyi, 70–84 İyi, 50–69 Orta, <50 Geliştirilebilir.
- **Uyku borcu**: gece başına `hedef − süre`; fazla uyku gece başına en çok 60 dk geri öder, borç 0'ın altına inmez.
- **Düzenlilik (SRI)**: ardışık gecelerde aynı dakikada aynı durumda (uyku/uyanık) olma oranı, `200·p − 100`.
- **Sosyal jetlag**: hafta sonu (cuma/cumartesi) ve hafta içi uyku orta noktaları farkı.
- **Öz-kontrol**: kendi yazdığımız 6 soru (nefes düzeni, gün içi uyuklama, dalma güçlüğü, gece uyanma, sabah yorgunluğu, bacak huzursuzluğu). Sonuç yalnızca "bir uzmana danışmayı düşün" der; **tanı değildir**. Lisanslı ölçeklerin (Epworth, ISI, STOP-Bang, PSQI) metni kullanılmaz.

### Rüya (`/dreams` sekmesi, `/dreams/:night`, `/dreams/interpret`)
- Kaydet ekranında rüya notuna **tür** (normal, berrak, kabus, tekrarlayan) ve **duygu** eklenir.
- Rüya sekmesi: "Rüyanı yorumla" kartı, içgörü kartı (premium) ve aranabilir/filtrelenebilir günlük.
- **Sembol yorumu** (`/dreams/:night`): 77 sembollük cihaz içi Türkçe sözlük; Türkçe eklere duyarlı, yanlış eşleşmeye karşı istisnalı kelime başı eşleşme.
- **Sorulu rüya yorumu**: rüyayı yaz veya günlükten seç → 6 soru (baskın duygu, uyanış hissi, kontrol, tanıdık kişiler, yaşam teması, tekrar) → genel tema, duygu-yaşam bağlantısı, kendine sorabileceklerin ve küçük bir öneri (ör. kabusta "sonunu yeniden yaz", huzursuz uyanışta 4-7-8 nefes). Çıkarım saf ve deterministik bir kural motorudur (`inferDream`), internet gerektirmez. "Kaydet" ile geceye bağlanır.
- Her yorum ekranında: "Rüya yorumları eğlence ve öz-yansıtma içindir; bilimsel veya tıbbi değildir."

### Dışa aktarma
Ayarlar → Veri → **CSV olarak kopyala** (premium). Başlık: `gece,yatis,uyanis,sure_dk,uyanis_hissi,etkenler,ruya_turu,not,dalma_dk,uyanma_sayisi,uyanik_dk,verim,evre_kaynagi`; RFC 4180 kaçırma, CRLF satır sonu.

### Hareket
Yeni ekranlar ana ekranlarla aynı hareket dilini kullanır: kademeli giriş, sayarak gelen skor, alttan büyüyen grafik çubukları, yöne göre kayan adım geçişleri, Premium açılınca rozet kutlaması ve "Rüyanı yorumla" ikonunda yavaş nefes animasyonu (`AppMotion.ambient`). Hareket azaltma açıkken hepsi son değere atlar.

## Ölçüm, enerji ve koç

Kapsam ve kabul kriterleri [`ISKELET.md`](ISKELET.md) içinde F11–F14 olarak tanımlıdır.

### Sağlık uygulamasından içe aktarma
- Ayarlar → Veri → **Sağlık uygulamasından içe aktar** (ücretsiz; Android'de Health Connect, iOS'ta Apple Sağlık; web'de görünmez). Kurulumun 3. adımında izin de istenebilir.
- Yalnız **okuma** izni istenir; son 30 gecenin uyku segmentleri okunur. Yatış, uyanış, ölçülen evreler, dalma süresi, uyanma sayısı ve uyanık süre bu segmentlerden çıkarılır. 2 saatten kısa uykular (kestirme) atlanır.
- Elle, günlükle ya da hareketle kaydedilmiş bir gecenin üzerine yazmadan önce tek seferlik onay istenir; "Hayır" denirse yalnız yeni geceler eklenir. Uyanma hissi, etkenler ve rüya notu korunur.
- Health Connect yüklü değilse yükleme bağlantısı, izin reddedilirse açıklama gösterilir; uygulama çalışmaya devam eder.

### Enerji planı (`/energy`)
- İki süreçli model: uyanık kalma baskısı (son gecenin eksiği ve 14 gecelik uyku borcu ile artar) ve uyanış saatine bağlı sirkadiyen ritim. Uyanıştan hedef yatışa 15 dk adımlı 0–100 enerji eğrisi çıkar.
- Zirve ve düşüş pencereleri, son kafein (hedef yatış − 8 sa), şekerleme (düşüşün başında en çok 20 dk) ve sakinleşme penceresi (yatıştan önceki 2 sa).
- Dün gecenin kaydı yoksa hedef uyanış ve süre kullanılır ve bu ekranda belirtilir. Her zaman "Bu bir tahmindir" notu görünür.

### Uyku penceresi koçu (`/coach`)
- 6 haftalık program. Başlangıç penceresi son 7 gecenin ortalama toplam uykusudur (15 dk'ya yuvarlı, 6 saat ile hedef süre arasında); uyanış saati sabit kalır.
- Her hafta sonunda son 7 gecenin uyku verimine bakılır: %90 ve üstü → +15 dk, %85–89 → aynı, %85 altı → −15 dk. Sabah günlüğü girilmiş gece 5'ten azsa öneri verilmez.
- Önerilen yatış = uyanış − pencere; ayarları kendiliğinden değiştirmez. "Bu program bir tedavi değildir" uyarısı her zaman görünür.

## Teknolojiler

| Alan | Kullanılan | Neden |
|---|---|---|
| Framework | **Flutter** (Dart 3, SDK `^3.9.2`), Material 3 | Tek kod tabanıyla iOS, Android ve web. Material varsayılanları (ripple, elevation, varsayılan AppBar) tema ile kapatıldı. |
| State | **flutter_riverpod** 3 | Provider'lar elle tanımlanır (`Provider`, `NotifierProvider`, `FutureProvider`). Ekran durumları `.autoDispose`. |
| Routing | **go_router** 17 | `StatefulShellRoute.indexedStack` ile 5 sekme; kurulum ve uyku modu için yönlendirme kuralları. |
| Grafik | **fl_chart** + özel `CustomPainter` | Trend çubukları `fl_chart` ile; halka ve yelpaze grafikleri sıfırdan `CustomPainter` ile çizildi. |
| Depolama | **shared_preferences** | Kayıtlar, ayarlar ve rutin JSON olarak cihazda. |
| Bildirim | **flutter_local_notifications**, **timezone**, **flutter_timezone** | Gece başına haftalık yatma hatırlatıcısı ve haftalık rapor. Bildirim payload'ı ilgili rotayı açar. |
| Ses | **just_audio**, **audio_session** | Döngüde çalan uyku sesleri, zamanlayıcı ve yumuşak kısma. iOS'ta `UIBackgroundModes: audio`. |
| Yerelleştirme | **flutter_localizations**, **intl** | TR locale; `NumberFormat` ile `8,25 sa`, `7s 42dk`, `HH:mm`. Metinler `AppStrings` sınıfında. |
| Font | **Nunito** + **Figtree** (`assets/fonts/`) | Çevrimdışı çalışsın diye uygulamaya gömülü; `google_fonts` kullanılmaz. |
| Lint | **very_good_analysis** | Katı lint kuralları; `flutter analyze` 0 uyarı. |
| Test | **flutter_test** (sdk) | Domain, provider, router ve widget testleri `test/` altında. |
| Sağlık | **health** | Health Connect ve HealthKit'ten yalnız uyku okuma. Ayrı repository değil, içe aktarma kaynağı (`HealthSleepSource`); kayıtlar `SleepRepository`'ye yazılır. |
| Sensör | **sensors_plus**, **wakelock_plus** | Uyku modunda ivmeölçerden hareket sayımı (~10 Hz) ve ekranı açık tutma. |
| Ses seviyesi | **record** | Yalnız genlik (dBFS) akışı; ses dosyası yazılmaz. |

**Kod üretimi yok:** `build_runner`, `freezed`, `json_serializable`, `riverpod_generator` ve `gen-l10n` kullanılmaz. Modellerin `copyWith`, `==`, `toJson` / `fromJson` metotları elle yazılır; `flutter run` öncesi ek adım gerekmez.

## Mimari

Feature-first klasör yapısı. Her özellik `domain` / `data` / `presentation` katmanlarına ayrılır.

```
lib/
  main.dart                  # Giriş: SharedPreferences, bildirim servisi, ProviderScope, UykuApp
  core/
    theme/                   # Renk, tipografi, boşluk, radius, gölge, hareket tokenları + ThemeData
    widgets/                 # SleepRingChart, SleepQualityFanChart, AppNavPanel, PrimaryPillButton…
    router/                  # go_router tanımı ve sayfa geçişleri
    providers/               # sharedPreferences, clock, notificationService
    notifications/           # NotificationService (yerel bildirimler; web'de no-op)
    strings/                 # AppStrings: kullanıcıya görünen tüm metinler
    utils/                   # Süre, saat ve ondalık biçimleyiciler
  features/
    sleep_summary/           # Bugün ekranı ve uygulama kabuğu
    sleep_log/               # SleepEntry, SleepRepository, Kaydet + sabah günlüğü, kalite, sağlık içe aktarma, hareketten evre
    trends/  sleep_quality/  insights/  weekly_report/  streaks/
    track_sleep/             # Uyku modu, akıllı alarm, hareket kaydı, gece sesleri, hipnogram kartı
    routine/  sounds/  chronotype/  onboarding/  settings/
    premium/                 # Entitlement, PremiumGate, /premium
    health/                  # Uyku sağlığı skoru, borç, SRI, jetlag, öz-kontrol
    dreams/                  # Rüya sekmesi, sembol sözlüğü, sorulu yorum, içgörüler
    energy/                  # Enerji planı (iki süreçli model)
    coach/                   # Uyku penceresi koçu (6 hafta)
  debug/                     # Bileşen galerisi
```

```mermaid
flowchart LR
  UI["presentation<br/>ekranlar + Notifier'lar"] -->|ref.watch| P["Riverpod provider'ları"]
  P --> R["domain<br/>abstract SleepRepository"]
  R -.uygular.-> L["data<br/>LocalSleepRepository<br/>(shared_preferences)"]
  S["HealthSleepSource<br/>(Health Connect / HealthKit)"] -.içe aktarma.-> P
  M["MovementRecorder · SoundLevelRecorder<br/>(sensors_plus / record)"] -.Uyku modu.-> P
  P --> D["domain hesapları<br/>StageEstimator · QualityClassifier<br/>TrendAggregator · AlarmPlan · Streaks<br/>HealthSnapshot · readDream · inferDream<br/>MovementStageEstimator · EnergyCurve · CoachPlan"]
```

- **domain**: değişmez modeller, saf hesaplama sınıfları ve `abstract interface class` repository'ler.
- **data**: `shared_preferences` üstünde yerel uygulamalar. Sağlık uygulaması, sensör ve mikrofon kaynakları arayüz arkasındadır; `main.dart` gerçeklerini override eder, web ve testlerde no-op ya da sahte sürümler kullanılır.
- **presentation**: ekranlar, ekrana özel widget'lar ve Riverpod `Notifier`'ları. UI repository'ye doğrudan dokunmaz, yalnızca provider okur.
- Zaman `clockProvider` üzerinden okunur. Böylece "bugün", "dün gece" gibi hesaplar tek kaynaktan gelir.

## Tasarım sistemi

Tüm görsel kararlar `core/theme` altındaki tokenlardadır. `core/theme` dışında sabit renk, font boyutu, `EdgeInsets` sayısı ya da `BorderRadius` yazılmaz. Tokenlar `ThemeExtension` üzerinden `context.colors` ve `context.text` ile okunur.

| Token | Açık | Koyu | Kullanım |
|---|---|---|---|
| `background` | `#F4EDE2` | `#1A1411` | Krem zemin |
| `surface` | `#FBF7F1` | `#251D19` | Kart ve kutular |
| `espresso` | `#2B211C` | `#F2EADF` | Birincil buton, seçili öğe |
| `sage` | `#8FAE86` | | REM, hedef üstü |
| `ember` | `#E27A4A` | | Derin, hedef altı, Uyku modu halkası |
| `honey` | `#E7B04A` | | Seçili sekme, ortadaki Kaydet butonu |
| `lavender` | `#B3A5D9` | | Yatış saati |

- **Tipografi**: başlık ve sayılarda Nunito (700–900), gövde metninde Figtree (400–700).
- **Boşluk**: `2 · 4 · 6 · 8 · 10 · 12 · 14 · 16 · 18 · 24 · 32 · 48`. Ekran kenar boşluğu 24.
- **Hareket**: halka dolumu 900 ms, sayfa geçişi 280 ms (solma + 16 px kayma), sekme girişinde sıralı beliriş, basılıyken 0,97 ölçek. Gölge yalnızca ipucu balonunda var.
- **Yasaklar**: gradient, cam efekti, neon, gölge yığını, ripple ve emoji arayüz öğesi.

Ayrıntılı kurallar [`CLAUDE.md`](CLAUDE.md), görsel referans `Uyku sağlığı uygulaması.html` dosyasındadır.

## Erişilebilirlik

- Dokunma hedefleri en az 44×44 pt.
- Metin kontrastı en az 4,5:1.
- İkon butonlarında ve grafiklerde `Semantics` etiketleri var (ör. "Dün gece: 7s 42dk. Hedefin yüzde 96 kadarı…").
- `textScaler` 1,3'te taşma olmaz.
- Hareket azaltma ayarı açıksa animasyonlar son karelerine atlar.
- "Uyandım" için basılı tutmaya alternatif erişilebilir bir onay eylemi var.

## Kurulum ve çalıştırma

Gereksinimler: Flutter stable (Dart `^3.9.2`), iOS için Xcode (dağıtım hedefi **iOS 15.0**; HealthKit yetkisi `ios/Runner/Runner.entitlements`), Android için Android SDK (**minSdk 26**, Health Connect gereği).

```sh
flutter pub get
flutter run                  # bağlı cihaz veya simülatör
flutter run -d chrome        # web (bildirimler web'de devre dışı)
```

İlk açılışta 3 adımlı Kurulum gelir, ardından Bugün ekranı açılır. Grafiklerin dolması için birkaç gece kaydet ya da debug derlemede **Ayarlar → Veri → Örnek verilerle doldur** ile son 60 geceyi örnek kayıtlarla doldur (aynı gecelerin üzerine yazar; son 10 gece hipnogram görünsün diye sentetik hareket verisi alır). Premium yüzeyleri görmek için debug derlemede `/premium` ekranındaki "Premium'u dene (geliştirici)" butonunu kullan.

Web derlemesini çevrimdışı ortamda sunmak için CanvasKit'i yerel paketle:

```sh
flutter build web --release --no-web-resources-cdn
```

### Uyku sesleri

`assets/sounds/` altında 4 MP3 var: `sleep_music`, `piano`, `sleep_cycle`, `lofi`. Yeni ses eklemek için dosyayı bu klasöre koy ve `lib/features/sounds/domain/sleep_sound.dart` içindeki `SleepSound`'a ekle.

## Doğrulama

Her değişiklikten sonra:

```sh
flutter analyze                                     # 0 sorun
flutter test                                        # tüm testler geçmeli
grep -rn "Color(0x" lib/ | grep -v core/theme       # boş olmalı
grep -rnE "Text\('[^']" lib/features                # boş olmalı
```

## Proje kuralları

- Tek doğruluk kaynağı [`CLAUDE.md`](CLAUDE.md): tokenlar, bileşenler, ekranlar ve yasaklar orada.
- Premium dalgasının kapsamı ve kabul kriterleri [`ISKELET.md`](ISKELET.md), ajan rolleri (Geliştirici / Testçi / Raportör) [`AGENT.md`](AGENT.md), geliştirme raporu [`docs/RAPOR.md`](docs/RAPOR.md).
- Sağlık, koç, gece sesleri ve rüya metinleri tanı koymaz, hastalık adı vermez, tedavi önermez; tahminler "tahmini / olabilir" diliyle sunulur.
- Kullanıcıya görünen her metin `lib/core/strings/app_strings.dart` içindedir.
- Commit mesajları `feat(summary): …`, `fix(theme): …` biçimindedir.
- Fontlar SIL Open Font License altındadır (`assets/fonts/OFL-*.txt`).
