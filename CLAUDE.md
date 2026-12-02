# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Sleep & Recovery Tracker (Flutter)

Bu dosya projede çalışan her ajanın ve geliştiricinin **tek doğruluk kaynağıdır**. Premium dalgasının kapsamı ve kabul kriterleri: `ISKELET.md`. Ajan rolleri (Geliştirici / Testçi / Raportör): `AGENT.md`. Renk, tipografi, ölçü, bileşen ve ekran kararları buradadır. Bir ekran promptu bu dosyayla çelişirse bu dosya kazanır; değişiklik gerekiyorsa önce burayı güncelle.

Görsel referans: `Uyku sağlığı uygulaması.html` (5 ekran × açık/koyu: Bugün, Trendler, Kalite, Kaydet, Akşam rutini) — **ana ekranlarda bu dosya kazanır**. Diğer ekranlar (Kurulum, Uyku modu, Ayarlar, Galeri) Design kanvası "Sleep & Recovery — Mobil Uygulama"ya göredir. Ölçüler 390×844 pt çerçeveye göredir.

---

## 1. Ürün özeti

- Uyku süresini, evrelerini (REM / Core / Post) ve kaliteyi gösteren sakin, premium bir takipçi.
- Uygulama yalnızca **Türkçe**dir.
- Veri kaynağı: cihazda (`shared_preferences`, JSON) elle kayıt + Uyku modu (evreler süreden/hareketten tahmin) + **Health Connect (Android)** / **Apple Sağlık (iOS)**'tan içe aktarılan, cihazın ölçtüğü evreler (Ayarlar → Veri).
- His: minimal, sakin, sıcak. Düz ve mat yüzeyler, kalın stroke'lu dairesel grafikler, yuvarlak hatlı kalın başlıklar.

## 2. Kesin yasaklar

- Gradient, cam (blur/glassmorphism), neon, gölge yığınları **yok**.
- Material varsayılan görünümü **yok**: ripple/ink splash, elevation gölgeleri, varsayılan `AppBar`, `FloatingActionButton`, `BottomNavigationBar`, `Card` elevation'ı kullanılmaz.
- `core/theme` dışında `Color(0x…)`, `Colors.*`, sabit `fontSize`, sabit `EdgeInsets` sayısı, sabit `BorderRadius` **yok**. Hepsi token'dan gelir.
- Widget içinde kullanıcıya görünen sabit string **yok**. Hepsi `AppStrings`'ten (`lib/core/strings/app_strings.dart`) gelir.
- Emoji UI öğesi olarak kullanılmaz.
- Tanı koyan, hastalık adı söyleyen veya tedavi öneren metin **yok**; sağlık ve rüya ekranları "tanı değildir / bilimsel değildir" notunu taşır. Lisanslı ölçeklerin (Epworth, ISI, STOP-Bang, PSQI) metni kullanılmaz.
- Sahte veri gerçekmiş gibi gösterilmez; fiyat vb. bilinmeyen değerler için mağaza verisi (RevenueCat/StoreKit) bağlanana kadar açıkça işaretli placeholder kullanılır.

## 3. Teknoloji yığını

`flutter pub add` ile güncel stable sürümleri ekle; sürümleri elle uydurma.

| Amaç | Paket |
|---|---|
| State | `flutter_riverpod` (elle yazılmış provider'lar) |
| Routing | `go_router` |
| Modeller | Düz Dart sınıfları; `copyWith`, `==`, `toJson`/`fromJson` elle yazılır |
| Grafik (bar) | `fl_chart` |
| Metin / biçim | `AppStrings` (düz Dart), `flutter_localizations` (sdk, yalnızca Material/Cupertino TR metinleri), `intl` (`NumberFormat`) |
| Depolama | `shared_preferences` |
| Bildirim | `flutter_local_notifications`, `timezone`, `flutter_timezone` |
| Ses | `just_audio`, `audio_session` (uyku sesleri; iOS'ta `UIBackgroundModes: audio`) |
| Font | `google_fonts` **yerine** fontları `assets/fonts/` altına göm (offline için) |
| Hareket (Uyku modu) | `sensors_plus` (ivmeölçer, ~10 Hz; iOS `NSMotionUsageDescription`), `wakelock_plus` (ekran açık) |
| Sağlık | `health` (yalnız uyku okuma: Health Connect `READ_SLEEP`, HealthKit okuma; Android minSdk 26, iOS 15.0) |
| Lint | `very_good_analysis` |
| Test | `flutter_test` (sdk); domain, provider, router ve widget testleri `test/` altında (golden yok) |

Diğer kurallar:

- Dart 3, null-safety, `sealed class` ve pattern matching serbest.
- **Kod üretimi yok**: `build_runner`, `freezed`, `riverpod_generator`, `json_serializable`, `gen-l10n` kullanılmaz; `*.g.dart` / `*.freezed.dart` dosyası olmaz. `flutter run` öncesi ek adım gerekmez.
- Riverpod: `Provider`, `NotifierProvider`, `AsyncNotifierProvider`, `FutureProvider` elle tanımlanır (`@riverpod` varsayılanına denk olarak ekran durumları `.autoDispose`). UI yalnızca provider okur, repository'ye doğrudan dokunmaz.

## 4. Klasör yapısı (feature-first)

```
lib/
  main.dart                     # giriş noktası + UykuApp (tema, router, TR locale)
  core/
    theme/                      # app_colors.dart, sleep_stage_colors.dart, app_typography.dart,
                                # app_spacing.dart, app_radius.dart, app_shadows.dart,
                                # app_motion.dart, app_theme.dart
    widgets/                    # imza bileşenler (bölüm 7)
    router/                     # app_router.dart, transitions.dart
    providers/                  # sharedPreferences, clock, notificationService
    notifications/              # NotificationService (flutter_local_notifications)
    strings/                    # app_strings.dart (tüm kullanıcı metinleri)
    utils/                      # formatters.dart (süre, saat, ondalık)
  features/
    sleep_summary/  { domain, data, presentation }
    sleep_quality/  { domain, data, presentation }
    track_sleep/    { domain, data, presentation }   # Uyku modu; hareket kaydı (MovementRecorder, LocalMovementRepository), hipnogram kartı
    trends/         { domain, data, presentation }
    sleep_log/      { domain, data, presentation }   # Kaydet; ortak SleepEntry + SleepRepository (+ rüya notu); sağlık içe aktarma (health_sleep_import, HealthSleepSource)
    insights/       { domain, presentation }         # Etken analizi (Trendler kartı)
    chronotype/     { domain, presentation }         # Kronotip testi
    weekly_report/  { domain, presentation }         # Haftalık rapor + Bugün kartı
    sounds/         { domain, data, presentation }   # Uyku sesleri, 4-7-8 nefes
    streaks/        { domain, presentation }         # Seriler ve rozetler
    routine/        { domain, data, presentation }   # Akşam rutini
    onboarding/     { domain, data, presentation }
    premium/        { domain, data, presentation }   # Entitlement, PremiumGate, /premium
    health/         { domain, data, presentation }   # Uyku sağlığı skoru, borç, SRI, jetlag, öz-kontrol
    dreams/         { domain, presentation }         # Rüya sekmesi, sembol sözlüğü, yorum, sorulu yorum (dream_interview), içgörüler
    energy/         { domain, presentation }         # Enerji planı (iki süreçli model, /energy, Bugün kartı)
    coach/          { domain, data, presentation }   # Uyku penceresi koçu (6 hafta, coach.v1)
    settings/       { domain, data, presentation }
  debug/
    component_gallery_screen.dart
```

- `domain/`: elle yazılmış değişmez modeller + **abstract** repository (`abstract interface class SleepRepository`).
- `data/`: `LocalSleepRepository` (shared_preferences). Sağlık uygulaması ayrı bir repository değil, içe aktarma kaynağıdır (`HealthSleepSource`, bkz. 4.1); kayıtlar yine `SleepRepository`'ye yazılır.
- `presentation/`: ekran, ekran-özel widget'lar, Riverpod controller'lar (`Notifier`).
- `core/theme/app_sizes.dart` (`AppSizes`): bileşen ölçüleri (dokunma hedefi, ikon, buton/chip yükseklikleri). Sabit boyut gerekiyorsa buraya ekle. İskelet yükseklikleri: `skeletonCard` 160, `skeletonMedium` 120, `skeletonRow` 88. Enerji grafiği `energyChart` 160 (çizgi `energyLine` 3), koç verim grafiği `coachChart` 96 (çubuk `coachBar` 18).

### 4.1 Veri akışı

- `main.dart`: `SharedPreferences` yüklenir ve `sharedPreferencesProvider`a override edilir (override edilmezse provider hata fırlatır). `notificationServiceProvider` web'de `NoopNotificationService`, diğer platformlarda `LocalNotificationService` ile gelir.
- Tek veri kaynağı `sleepLogProvider`dır (`features/sleep_log/presentation/sleep_log_providers.dart`, `AsyncNotifier<List<SleepEntry>>`, geceye göre artan sıralı). Bugün, Trendler, Kalite, Seriler, Rapor ve Etken analizi bu listeden türeyen provider'larla hesaplanır. Ayrı kalıcı özet tutulmaz.
- Kayıt kimliği gece anahtarıdır: `SleepEntry.id = nightKey(nightOf(wake))` (`2026-09-24`; uyanıştan 12 saat geriye gidilerek bulunan akşam). Tarih aritmetiğinde `addDays`/`dateOnly` kullan (DST güvenli). Gece başına tek kayıt vardır.
- `SleepEntry` rüya alanları: `note` (serbest metin), `DreamKind? dreamKind` (normal, lucid, nightmare, recurring) ve `List<DreamEmotion> dreamEmotions` (calm, joy, fear, sadness, anger, confusion). Enumlar `features/sleep_log/domain/dream_tags.dart`'tadır (`sleep_log` → `dreams` bağımlılığı yoktur; tersi vardır). Boş/null alanlar JSON'a yazılmaz; `fromJson` eksik veya bilinmeyen tür/duyguyu sessizce atlar. `copyWith(dreamKind: null)` türü temizler.
- `SleepEntry` sabah günlüğü (F11a): `int? latencyMinutes`, `int? awakenings`, `int? wasoMinutes` (null = girilmedi; JSON `latency`/`awakenings`/`waso`, null yazılmaz). Türetilen: `timeInBedMinutes` (= `durationMinutes`), `totalSleepMinutes` (TST; dalma/uyanık girildiyse `max(0, süre − dalma − uyanık)`, yoksa süre), `efficiencyPercent` (dalma veya uyanık girildiyse `round(TST/süre·100)`, yoksa null). Kalite sınıflandırıcı ve sağlık skoru/borç TST kullanır (alanlar boşken değer değişmez); ekranda süre yine yatakta geçen süredir.
- Evre kaynağı: `StageSource stageSource` (`duration`, `diary`, `movement`, `health`; varsayılan `duration` JSON'a yazılmaz) ve `SleepStages? measuredStages` (JSON `stages`). Öncelik `health` > `movement` > `diary` > `duration`. Evreler **yalnız** `stagesOf(entry)` ile okunur (`sleep_entry.dart`): `measuredStages` varsa o, yoksa `StageEstimator.estimate(totalSleepMinutes)`. `health` dışındakiler ölçüm değildir; UI kaynağı yazar ("Evreler süreden / toplam uykudan / hareketten tahmini", "Evreler sağlık uygulamasından (cihaz ölçümü)"; evresiz sağlık gecesinde "Süre sağlık uygulamasından; evreler toplam uykudan tahmini" — `entryStageSourceLabel`).
- Hareket (F11b): Uyku modu ekranı (`_Tracking`) açılınca `movementRecorderProvider` başlar (ayar `UserSettings.movementTracking`, varsayılan açık; web'de `NoopMovementSensor`). `MovementCounter` her takvim dakikası için ivme büyüklüğü farkı > 0,2 m/s² olan örnekleri sayar; örneği olmayan dakika `-1`. Veri `movement.<gece>` anahtarında (`MovementNight`: başlangıç + int listesi), her yeni dakikada yazılır, 90 geceden eskisi silinir. `main` gerçek sensör/wakelock'u override eder; varsayılanlar no-op (testte sahte). "Uyandım"da `MovementStageEstimator.estimate` (`sleep_log/domain/movement_stages.dart`, eşikler `MovementStageRules`) hipnogram üretir; ≥60 geçerli dk varsa `applyMovement` kaydı `movement` yapar, kullanıcı günlük girmediyse dalma/uyanık da hareketten dolar. Yetersizse (geçerli dk < 60 ya da hiç uyku dakikası çıkmadı) eski tahmin. Hareketten dolan günlük `diaryFromMovement: true` ile işaretlenir: aynı gece yeniden takip edilince bu değerler yeniden hesaplanır (yetersiz hareket varsa silinir); kullanıcı Kaydet'te değiştirir ya da temizlerse işaret kalkar, değerler korunur, kaynak `movement` ve `measuredStages` aynen kalır (V9). `nightMovementProvider(gece)` hipnogramı veriden yeniden hesaplar (deterministik).
- Sağlık içe aktarma (F11c): `healthSleepSourceProvider` (`sleep_log/data/health_sleep_source.dart`) varsayılan `NoopHealthSleepSource` (`platform: none`, web/test); `main` Android/iOS'ta `PluginHealthSleepSource` (`health` paketi) ile override eder. Kaynak `availability()` (Android'de `getHealthConnectSdkStatus`: yüklü değil / güncellenmeli), `requestPermission()` (yalnız okuma), `fetch(from, to)` ve `install()` verir; paket türleri kendi `HealthSleepSegment`/`HealthSleepKind`'ımıza çevrilir (Health Connect oturum ve "unknown" → inBed, sleeping → asleep, awakeInBed → awake; iOS core → light). Dönüşüm saf: `healthNightsFromSegments` (`sleep_log/domain/health_sleep_import.dart`): uçlar dakikaya yuvarlanır; 2 saatten uzun boşluk yeni oturum; uykusu 120 dk'dan az oturum (kestirme) atlanır; gece = `nightOf(uyanış)`, aynı geceye düşen oturumlardan uykusu çok olan seçilir; yatış/uyanış inBed ve uyku segmentlerinin uçları; her dakika onu kapsayan en öncelikli türü alır (derin > REM > hafif > evresiz uyku > uyanık > yatak dışı > yatakta), böylece çakışmalar iki kez sayılmaz. Evre toplamları yalnız evreli dakikalardan (`measuredStages`; evreli dakika yoksa null → TST'den tahmin); dalma = ilk uykuya kadarki dakikalar, uyanık (`wasoMinutes`) = ilk uykudan sonraki uyku dışı dakikalar (boşluklar dahil), uyanma = ilk ve son uyku arasındaki uyku dışı bölüm sayısı; yalnız "yatakta" varsa bu alanlar null. Kayıt `stageSource: health`, `diaryFromMovement: false`; `mergeHealthEntry` mevcut kaydın uyanış hissi, etkenler, not ve rüya alanlarını korur. Çakışma kuralı (`healthImportControllerProvider.run(confirm:)`): son 30 gece okunur; mevcut kayıt `duration`/`diary`/`movement` ise tek onay sayfası ("N gecede…"), hayır denirse yalnız kaydı olmayan ve zaten `health` olan geceler yazılır; `health` kayıtlar sormadan yenilenir. Durumlar: idle, unavailable (Health Connect yok/güncel değil → yükleme bağlantısı), denied, importing, failed, done(count, skipped). Gecenin çakışmasız segmentleri `healthsleep.<gece>`'de (`LocalHealthNightRepository`, 90 gece temizliği, "Verileri sil" de siler); `healthNightProvider(gece)` hipnogramı `hypnogramFromSegments` ile üretir (yatakta/uyanık = Uyanık satırı, evresiz uyku çizilmez). V9: `applyMovement` ve `TrackController.finish()` `health` kaydını değiştirmez; hareket verisi yine `movement.<gece>`'ye yazılır.
- Şimdiki zaman yalnızca `clockProvider`dan okunur. `todayProvider` uygulama öne gelince (`AppLifecycleListener.onResume`) invalidate edilir.
- `settingsControllerProvider` (`UserSettings`): `onboardingDone` ve `trackingStart` (Uyku modu) alanlarını içerir. `appRouterProvider` bu iki alanı dinleyip `redirect` ile kurulum ve uyku modu kilitlerini uygular (`AppRoutes.beforeOnboarding`, `AppRoutes.whileTracking`). Yeni tam ekran rota eklerken bu kümeleri gözden geçir.
- `pendingDreamDraftProvider` (`log_editor.dart`): sorulu rüya yorumu kaydedilecek gece bulamazsa not/tür/duyguyu yalnız bellekte taşır; Kaydet ekranı notu boş ilk geceye uygular, gece kaydedilince temizlenir.
- Bildirim payload'ı rota string'idir; `UykuApp` bunu `router.push` ile açar. Açılışta `syncReminder()` planlı bildirimleri yeniden kurar.
- Dolu ekranları görmek için uygulamada **Ayarlar → Veri → Örnek verilerle doldur** kullanılır (yalnızca `kDebugMode`; onay sayfasından sonra son 60 geceyi `buildSampleEntries` — `features/settings/domain/sample_data.dart` — ile yazar, aynı gecelerin üzerine yazar). Gecelerin ~%40'ında sözlük sembolleri içeren rüya notu, tür ve duygu; rüyaların ~%15'i kabus. Son 10 gece için `buildSampleMovement` sentetik hareket dizisi yazar (sabit tohum) ve `applySampleMovement` o geceleri `movement` kaynağına çevirir; hipnogram görünür.

## 5. Tasarım tokenları

### 5.1 AppColors

| Token | Light | Dark | Kullanım |
|---|---|---|---|
| `background` | `#F4EDE2` | `#1A1411` | Scaffold (krem) |
| `surface` | `#FBF7F1` | `#251D19` | Kart, tile, tab bar |
| `surfaceMuted` | `#E8DFD1` | `#352B25` | Halka track'i, skeleton, segment zemini |
| `border` | `#DCD0BF` | `#40352D` | İnce ayraçlar, pasif plan kartı kenarı |
| `textPrimary` | `#2B211C` | `#F2EADF` | Ana metin |
| `textSecondary` | `#6F5F54` | `#B3A395` | İkincil metin, birimler, caption (≥4.5:1) |
| `espresso` (primary) | `#2B211C` | `#F2EADF` | Primary buton, seçili pill, seçili tab |
| `onEspresso` | `#F4EDE2` | `#2B211C` | Primary üstündeki metin/ikon |
| `espressoSoft` | `#6B5549` | `#A38878` | Toplam uyku halkası, Post |
| `espressoDeep` | `#2B211C` | `#5C463B` | Toplam halkası uç rozeti |
| `panel` | `#2B211C` | `#30251F` | Sleep Quality alt paneli |
| `onPanel` / `onPanelMuted` / `panelOutline` | `#F2EADF` / `#CDBFB1` / `#8A776A` | aynı | Panel içi metin ve outline butonlar |
| `sageTint` / `sageText` | `#DCE6D5` / `#43603C` | `#2E3A2B` / `#AECBA5` | DeltaBadge |
| `emberTint` / `emberText` | `#F6DCCD` / `#8A3A17` | `#3D2419` / `#F0A07A` | Negatif DeltaBadge |
| `honeyTint` / `honeyText` | `#F5E3BC` / `#7A5712` | `#3D3020` / `#E7B04A` | Öneri kartı ikon dairesi |
| `espressoSlice` | `#2B211C` | `#7A6254` | Fan grafiğinde "İyi" dilimi |
| `chipLine` | `#B8A999` | `#6B5B50` | Outline chip/stepper kenarı, kapalı switch |
| `goalLine` | `#8A776A` | `#8A776A` | Trend grafiği kesikli hedef çizgisi |
| `outline` | `#2B211C` %14 | `#F2EADF` %16 | Kart içi ayraç |

Dark tema koyu espresso tabanlıdır; saf siyah (`#000`) kullanılmaz.

### 5.2 SleepStageColors (tema bağımsız)

| Evre / anlam | Ana | Deep (rozet, dolu ikon dairesi) |
|---|---|---|
| `sage`: Normal, REM halkası, hedef üstü | `#8FAE86` | `#56704F` |
| `ember`: Core, Düzensiz, hedef altı, Track Sleep halkası | `#E27A4A` | `#A94F26` |
| `honey`: REM (fan), "En avantajlı", FloatingCenterAction | `#E7B04A` | `#A87A1F` |
| `lavender`: İnsomniak, yatış saati | `#B3A5D9` | `#6E5CA3` |
| `espressoSoft`: Toplam, Post | tema değeri | tema `espressoDeep` |

Evre renkleri ve kullanımları:

- Fan grafiğinde Core dilimi `espresso`dur: light'ta `#2B211C`, dark'ta `#7A6254`.
- Krem ikon yalnızca **deep** tonların üzerine konur. Ana tonlar (sage/honey) üzerine krem metin/ikon konmaz, kontrast yetmez.
- Renkle ayrılan her şey ikinci bir ipucu taşır: konum, etiket veya lejant.

### 5.3 AppTypography

Fontlar: **Nunito** (başlık ve sayılar, 700/800/900) ve **Figtree** (gövde, 400/500/600/700). Fallback: `system-ui`.

| Stil | Font | Ağırlık | Boyut / satır | Not |
|---|---|---|---|---|
| `displayNumber` | Nunito | 900 | 40 / 40, tracking −1 | Trend ortalaması. Birim 18pt/800 `textSecondary` |
| `ringValue` | Nunito | 900 | 24 / 26 | Halka merkezindeki süre |
| `clockValue` | Nunito | 800 | 32 / 32 | Kaydet ekranı saatleri |
| `eyebrow` | Figtree | 600 | 13 / 18 | Başlık üstü satır (`textSecondary`) |
| `cardTitle` | Figtree | 700 | 15 / 20 | Kart ve grup başlığı |
| `bodySmall` | Figtree | 400 | 13 / 19 | Kart açıklaması |
| `navLabel` | Figtree | 700 | 11 / 14 | Alt panel etiketi, grafik ekseni |
| `displayClock` | Nunito | 900 | 72 / 72, tracking −2 | Yalnızca Track Sleep |
| `titleLarge` | Nunito | 800 | 28 / 32 | Ekran başlığı |
| `titleMedium` | Nunito | 700 | 20 / 26 | Alt başlık ("Uyku süren") |
| `metric` | Nunito | 800 | 22 / 22 | StageMetricTile değeri, birim 13/700 |
| `button` | Nunito | 800 | 17 / 20 | Pill butonlar |
| `bodyLarge` | Figtree | 400 | 16 / 24 | Açıklama |
| `bodyMedium` | Figtree | 500 | 14 / 20 | Satır değeri, lejant |
| `label` | Figtree | 700 | 12 / 16, tracking +0.06em, BÜYÜK HARF | Grup başlığı |
| `caption` | Figtree | 500 | 12 / 16 | Yasal metin, ipucu |

Sayı biçimi TR locale'e göredir, `NumberFormat` kullan:

- Ondalık ayırıcı virgüldür: **8,25 sa**.
- Süre: `7s 42dk` (EN `7h 42m`); evre değerleri `1:54 sa`; hedef `8 saat`.
- Saat formatı `HH:mm`.
- Aralıklarda en-dash kullanılır: `06:30 – 07:00`.

### 5.4 AppSpacing

`xxs 2 · xs 4 · xsPlus 6 · sm 8 · smPlus 10 · md 12 · mdPlus 14 · lg 16 · lgPlus 18 · xl 24 · xxl 32 · xxxl 48`

- Bölüm arası boşluk `lgPlus` (18), tile ızgarası `smPlus` (10).

- Ekran yatay padding'i `xl` (24).
- Üst içerik SafeArea + 8 ile başlar. Kanvastaki 56pt üst boşluk durum çubuğunu temsil eder; sahte status bar çizme.
- Thumb-zone CTA:
  - Tab bar varsa tab bar'ın `lg` (16) üstünde durur.
  - Tab bar yoksa SafeArea'nın `lg` üstünde durur.

### 5.5 AppRadius

`sm 8 · md 12 · mdPlus 16 · lgMinus 18 · lg 20 · lgPlus 24 · xl 28 · pill = StadiumBorder`

| Radius | Kullanım |
|---|---|
| `lg` | Tile ve stat kartı |
| `mdPlus` / `lgMinus` | Kalite satırı / rutin adımı |
| `lgPlus` | Grafik kartı, Kaydet kartı |
| `xl` | Grup kartı, alt panel üst köşeleri |
| `pill` | Butonlar, segment kontrol, gün şeridi |

### 5.6 AppShadows

- `none` varsayılandır.
- `lift` = `0 8 24` ile `espresso` %10, yalnızca tooltip için.
- Başka hiçbir yerde gölge yok.

### 5.7 AppMotion

| Token | Değer |
|---|---|
| `ringFill` | 900ms, `Curves.easeOutCubic`; halkalar arası 120ms gecikme |
| `pageTransition` | 280ms: fade + 16px dikey kayma, `CustomTransitionPage` |
| `sliceSelect` | 180ms, `easeOut`; seçili dilim 8px dışa |
| `celebrate` | 400ms bounce (rozet ölçeği 1 → 1.35 → 1) + `HapticFeedback.lightImpact()` |
| `holdToConfirm` | 1200ms lineer; bırakınca 150ms'de sıfıra döner |
| `skeletonPulse` | 900ms, opaklık 1 ↔ 0.5 (shimmer **değil**) |
| `entrance` | Sekme içeriği ilk açılışta: 420ms `easeOutCubic`, solma + 12px yükselme, öğe başı 45ms gecikme (en çok 5 öğe). Sonradan kaydırılarak gelenler animasyonsuz |
| `tabSwitch` | 220ms; sekme değişince içerik %40 opaklıktan ve 8px aşağıdan gelir |
| `pressScale` | Basılıyken 0.97 ölçek (`toggle` süresiyle), opaklık düşüşüyle birlikte |
| `swap` | 240ms; buton etiketi değişince (ör. "Kaydedildi") solma + 0.97 → 1 ölçek |
| `chartMorph` | 380ms `easeOutCubic`; trend çubukları aralık değişince akar |
| `popScale` | 0.94; hafif ölçekli giriş (`Entrance(scaleFrom:)`): rüya yorumu "Genel tema" kartı, etiket çipleri, boş durum ikonu |
| `ambient` | 4000ms tam döngü, ölçek 1 ↔ `ambientScale` 1.04 (sinüs); yalnız Rüya sekmesindeki "Rüyanı yorumla" ikonu (`AmbientBreath`). Hareket azaltmada durağan, `TickerMode` kapalıyken (ekran dışı sekme/rota) durur |

Hareket yardımcıları (`core/widgets/entrance.dart`, `core/widgets/motion.dart`):

- `Entrance`: `TabPage` ve `FullPage` öğeleri ilk açılışta kademeli gelir (`entrance`). `offset: 0` yalnız solma, `scaleFrom` hafif ölçek.
- `CountUp`: skor sayıları 0'dan `ringFill`/`ringCurve` ile sayar (halka dolumuyla senkron); ara değerler semantikten çıkarılır, son değeri üstteki `Semantics` okur.
- `CelebrateBounce`: `celebrate` deseni (1 → 1.35 → 1 + `HapticFeedback.lightImpact`), bir kez ("Premium aktif").
- `GrowIn`: grafik çubukları ilk açılışta 0'dan büyür (`chartMorph`, Uyku sağlığı 30 gece grafiği).
- `PremiumGate` kilitli ↔ açık geçişi `swap` ile solar; `PrimaryPillButton` etkin/pasif opaklığı `swap` ile geçer; `StepProgress` segmentleri `pageTransition` ile soldan dolar; rüya yorumu adımları ileride sağdan, geride soldan kayar (fade + 16px).
- Süreler `AppMotion.of(context, d)` ile alınır (hareket azaltmada `Duration.zero`).

`MediaQuery.disableAnimations` true ise animasyonlar son değere atlar.

### 5.8 ThemeData

- `useMaterial3: true` açık kalır, ama varsayılanlar ezilir:
  - `splashFactory: NoSplash.splashFactory`
  - `highlightColor: transparent`
  - `scaffoldBackgroundColor: background`
- `ColorScheme` tokenlardan kurulur: `primary=espresso`, `onPrimary=onEspresso`, `surface=surface`.
- Tüm renk ve metin tokenları `ThemeExtension<AppColors>` üzerinden `context.colors`, `context.text` ile okunur.

## 6. Navigasyon

- `go_router` + `StatefulShellRoute.indexedStack` ile 5 sekme (HTML'deki alt panel):
  - **Bugün** `/` · **Trendler** `/trends` · ortada **Kaydet** `/log` · **Kalite** `/quality` · **Rüya** `/dreams` (ikon `AppIcons.dream`)
- Tam ekran rotalar (shell dışı): `/onboarding`, `/track`, `/settings`, `/goals`, `/chronotype`, `/report`, `/sounds`, `/breathe`, `/badges`, `/premium`, `/health`, `/health/check`, `/routine` (Bugün öneri kartı ve Ayarlar'dan `push`), `/energy` (Bugün `EnergyNextCard`'dan `push`), `/coach` (Uyku sağlığı ekranındaki kart ve Ayarlar → Uyku'dan `push`; kilit kümelerinde yok), `/dreams/interpret` (`?night=` opsiyonel; `/dreams/:night`'tan **önce** tanımlanır), `/dreams/:night`, `/debug/gallery` (yalnızca `kDebugMode`). Ortak iskelet `FullPage` (`core/widgets/full_page.dart`).
- Kurulum bitmeden yalnızca `/onboarding` ve `/chronotype` açılır; Uyku modu açıkken yalnızca `/track`, `/sounds`, `/breathe`.
- Bildirime dokunulunca payload'daki rota açılır (haftalık rapor → `/report`).
- `AppNavPanel` özel widget'tır:
  - Ekran altına yapışık `panel` renkli blok, üst köşeler `xl` (28), içerik yüksekliği 72 + alt güvenli alan (en az 24).
  - 5 kolon; etiket + 22pt ikon. Seçili `honey`, diğerleri `onPanelMuted`.
  - Ortada `FloatingCenterAction` (64pt honey daire, 4px panel halkası, 30pt yukarı taşar) + "Kaydet" etiketi.
- Ayarlar, Bugün başlığındaki sağ üst `CircleIconButton`'dan açılır.
- İlk açılış: Kurulum → Bugün. Paywall yalnızca `/premium` ekranıdır (açılışta zorla gösterilmez); kilitli yüzeyler `PremiumGate` ile sarılır. Gerçek ödeme henüz yok: fiyat açık placeholder, debug'da yerel kilit açma butonu.
- Uyku modu açıkken uygulama her açılışta `/track`'e yönlenir.

## 7. İmza bileşenler (`core/widgets/`)

Hepsi yalnız token kullanır, light ve dark'ta çalışır.

1. **`SleepRingChart`**
   - Parametreler: `List<RingSegment> rings` (`value 0–1`, `color`, `badgeColor`, `IconData icon`), `double size`, `double strokeWidth = 20`, `double gap = 8`, `Widget? center`, `bool celebrate = false`.
   - `CustomPainter`. Halkalar dıştan içe çizilir ve her halkanın arkasında `surfaceMuted` track vardır. Stroke ucu yuvarlaktır, başlangıç −90°'dir.
   - Uç rozeti: yarıçap 12, `badgeColor` dolgu, içinde 12pt krem ikon. Konumu `c + r·cos(a)`, `c + r·sin(a)` ile hesaplanır.
   - `AnimationController` + `Interval` ile halka başına 120ms kaydırma.
   - `value ≥ 1` iken 0.9999'a kırp.
   - `Semantics(label:)` ile değerleri okunur hale getir.
2. **`SleepQualityFanChart`**
   - Parametreler: `List<FanSlice> slices` (`label`, `value`, `color`), `double sweepAngle = 120°`, `ValueChanged<int?> onSelect`.
   - Merkez widget'ın alt ortasındadır. Dilimler −150°'den −30°'ye değerle orantılı açılarla dizilir.
   - Dilim araları 2px `background` stroke'tur.
   - Dokunulan dilim 8px dışa kayar ve `lift` gölgeli espresso tooltip gösterir ("Normal · %38").
   - Hit test açı ve yarıçapla yapılır.
   - Ekranda espresso panelin **arkasında** durur (`Stack`): panelin üst kenarı merkezin 32pt üstündedir.
3. **`StageMetricTile`**
   - `label`, `value`, `unit`, `color`.
   - `surface` zemin, `lg` radius, 14/12 padding.
   - Üstte 10pt renkli nokta + `caption`, altta `metric` + birim.
4. **`PrimaryPillButton`**
   - 56 yükseklik, pill, espresso.
   - `label` + opsiyonel sağ ikon.
   - `onPressed == null` → %40 opaklık.
   - `holdToConfirm` varyantı Track Sleep'te kullanılır: 64 yükseklik, soldan dolan honey, içinde küçük ilerleme halkası.
5. **`CircleIconButton`**
   - 48pt (onboarding'de 56).
   - `outline` (1.5px `textPrimary`) ve `filled` (espresso) varyantları var.
   - Zorunlu `semanticLabel`.
6. **`DeltaBadge`**
   - 32 yükseklik pill.
   - `sageTint` zemin, `sageText` metin, yukarı ok.
   - Negatif değişimde ember tint + aşağı ok.
7. **`LegendDot`**
   - 10pt nokta + `bodyMedium` etiket.
   - `Wrap(spacing: 18, runSpacing: 10)`.
8. **`FloatingCenterAction`**
   - 68pt honey daire, espresso ikon, panel renginde 4px halka.
   - Panel barının 28pt üstüne taşar.

9. **`HypnogramChart`** (`core/widgets/hypnogram_chart.dart`)
   - Parametreler: `List<HypnogramRow> rows` (etiket + renk, yukarıdan aşağı), `List<int?> minutes` (dakika başına satır sırası; `null` çizilmez), `DateTime start`, `semanticLabel`, opsiyonel `tooltipFor`.
   - `CustomPainter`: satır kılavuzları `outline`, ardışık aynı satır dakikaları yuvarlak blok (satırın %62'si), satır değişiminde ince bağ; altta başlangıç/orta/bitiş `HH:mm`. Satır yüksekliği `AppSizes.hypnogramRow` 28.
   - Satırlar ve renkler (`hypnogramRows`): Uyanık `lavender`, REM `sage`, Hafif `espressoSoft`, Derin `ember` (Bugün halkalarıyla aynı). Etiket ikinci ipucudur.
   - İlk açılışta soldan açılır (`chartMorph`, hareket azaltmada anında). `tooltipFor` verilirse dokunma/sürükleme dikey çizgi + `lift` gölgeli espresso balon ("23:40 · Derin").
   - `MovementBarsChart`: dakikalık hareket sayısı çubukları (karekök ölçek, `-1` boş), yükseklik `AppSizes.movementChart` 64.

Ek paylaşılanlar:

- `AppTabBar`
- `SegmentedPill`: `surfaceMuted` zemin, seçili espresso, 40 yükseklik.
- `DayStrip`: 7 × 44×64 pill. Seçili olan espresso; hedef tutan günün altında 4pt sage nokta.
- `SettingsGroup` / `SettingsRow`.
- `SkeletonBlock`.
- `EmptyState`, `ErrorState`.
- `PremiumGate` / `PremiumLockCard` (`features/premium/presentation/premium_gate.dart`; premium provider'ına bağlı olduğu için `core/widgets` dışında): `PremiumGate(child:, preview:, title:, message:)`. Premium açıksa `child`; kapalıyken `child` yerini korur ama `surfaceMuted` örtüyle gizlenir (blur yok) ve üstte kilit kartı (honey tint daire + kilit ikonu, başlık, açıklama, "Premium ile aç" → `/premium`). `preview` verilirse örtü yerine önce kısıtlı içerik, altında kilit kartı.

## 8. Ekranlar

| Ekran | Kanvas | Özet |
|---|---|---|
| Bugün | HTML 1 | Tarih + selam + ayarlar butonu → SleepRingChart 240pt (dış toplam/hedef, orta sage REM, iç ember Derin) merkezde "Dün gece · 7s 42dk" → 3 StageMetricTile (REM, Derin, Hafif; `stagesOf`) + kaynak satırı ("Evreler süreden/hareketten tahmini") → verim girildiyse "Uyuma süresi" / "Uyku verimi %88" kartı (`SleepEfficiencyRows`) → hareket/sağlık kaynaklı gecede `HypnogramCard` ("Gece boyunca evreler", "Hareketten tahmini"; temel grafik ücretsiz, `PremiumGate(preview:)` ile dokunmalı dakika ayrıntısı + "Hareket grafiği" premium; "tıbbi ölçüm değildir" notu) → DeltaBadge (geçen haftaya göre) → öneri kartı + "Akşam rutinini aç". |
| Kaydet | HTML 4 | Geri + "X gecesi" → yatış/uyanış ±5 dk → toplam → "Nasıl uyandın?" 5 chip → "Uykunu etkileyenler" 7 chip → katlanabilir "Sabah günlüğü (isteğe bağlı)" (`MorningDiarySection`; dalma 0–180/5 dk, uyanma 0–10/1, uyanık 0–240/5 dk; −/+ `CircleIconButton`, girilmemişken "Girilmedi", ilk + bir adım yazar; girilince "Uyuma süresi" ve "Uyku verimi"; "Temizle" null'a döner; hareket kaynaklı gecede "Değerler hareketten tahmini; istersen düzelt."; değerler "Kaydedildi" karşılaştırmasına girer; kaydedince kaynak `diary`/`duration`, `movement`/`health` korunur) → "Uykuyu kaydet" (kaydedilince sage "Kaydedildi"). Altta "Uyku modunu başlat". |
| Akşam rutini | HTML 5 · `/routine` | Tam ekran `FullPage` (geri butonlu); Bugün'deki "Akşam rutinini aç" ve Ayarlar → Uyku → "Akşam rutini"nden `push` ile açılır. Hatırlatıcı switch → ilerleme çubuğu → 5 işaretlenebilir adım. |
| Uyku Kalitesi | HTML 3 | "Son 30 gece" → 5 dilimli fan (Dinlendirici, İyi, Orta, Bölünmüş, Uykusuz), merkezde "%60 iyi geçen gece" → seçilebilir satır listesi. |
| Trendler | HTML 2 | Hafta/Ay/Yıl SegmentedPill → ortalama + DeltaBadge → `fl_chart` yığılı bar (Derin/REM/Hafif), kesikli hedef çizgisi, seçili bar tam opak → Ort. yatış / Ort. uyanış kartları. |
| Uyku modu | Uyku modu | Her zaman dark. Pill "Uyku modu" → 300pt ember halka içinde `displayClock` ve geçen süre → alarm penceresi → hareket takibi açık ve sensör varsa yerleşim ipucu kartı ("Telefonu yatağın üzerine, yastığın yanına koy; şarja takılı tut…") → "Bitirmek için basılı tut" + hold-to-confirm "Uyandım" (1.2s). Takip ekranı açıkken `MovementRecorder` çalışır ve `WakelockPlus` ekranı açık tutar; "Uyandım", iptal ve ekranın dispose'u aboneliği ve kilidi kesin kapatır. Bitince "Günaydın" özeti; kayıt hareketten evre alır. Ayarlar → Uyku → "Uyku modunda hareket takibi" (web'de gizli). `// TODO(uyku): screen_brightness ile parlaklığı düşür, çıkışta geri al.` |
| Kurulum (3 adım) | Kurulum 1–3 | Üstte 3 pill segment ilerleme. 1: hedef süre (±0.25 sa, 5–11 sa aralığı). 2: yatış saati, özel `BedtimePicker` (iki `CupertinoPicker`, 15 dk aralık; seçim bandı `espresso` pill, seçili satır `onEspresso` kalın, diğerleri `textSecondary`) + hesaplanan alarm penceresi. 3: Bildirim ve Sağlık izin kartları (Sağlık kartı yalnız Android/iOS'ta; "İzin ver" `HealthSleepSource.requestPermission`'a gider, yalnız izin ister, içe aktarmaz; red/Health Connect yoksa açıklama gösterir, akış sürer). Alt CTA'lar: Devam / Başlayalım. |
| Ayarlar | Ayarlar | Gruplar: Üyelik (Premium satırı, Aktif/Kapalı → `/premium`), Uyku, Uygulama, Veri. Veri'nin ilk satırı "Sağlık uygulamasından içe aktar" (`HealthImportRow`, ücretsiz; değer Android "Health Connect" / iOS "Apple Sağlık", aktarılırken "Aktarılıyor…", reddedilince "İzin yok"; web/masaüstünde yok): izin → son 30 gece → çakışmada `confirmSheet` ("Evet, değiştir" / "Hayır, yalnız yeni geceler") → toast "N gece içe aktarıldı"; red açıklama sayfası, Health Connect yoksa yükleme sayfası. Kart `xl` radius. Satır 60pt: 36pt dolu **deep** renk daire + krem ikon, etiket, değer, chevron. Ayraç 1px `border`, 66pt içeriden başlar. |
| Etken analizi | Trendler altı kartı | Son 60 gecede her etken için etkenli/etkensiz gecelerin ortalama süresi ve iyi gece oranı; her iki tarafta en az 3 gece. Evreler tahmini olduğundan evre karşılaştırması yapılmaz; "neden-sonuç değildir" notu gösterilir. |
| Kronotip testi | `/chronotype` | 5 soru (kısaltılmış Horne–Östberg puanlaması: ≤11 akşamcı, ≥18 sabahçı) → tür + önerilen yatış (doğal uyanış − hedef süre, 15 dk'ya yuvarlı). Kurulum 2. adımdan ve Ayarlar'dan açılır; kurulumda saati geri döndürür, sonrasında ayara yazar. |
| Haftalık rapor | `/report` | Pazar akşamından cumartesi akşamına 7 gece. Ortalama + önceki haftaya fark, kayıtlı/hedefe ulaşılan gece, ort. yatış/uyanış, düzenlilik (yatış sapması), en iyi gece, en sık etken. Pazar 09:00 bildirimi (ayarla kapatılır); pazar günü Bugün'de kart. |
| Akıllı alarm | Uyku modu | Hafif uykuyu **ölçmez**: 15 dk dalma + 90 dk döngü varsayımıyla pencere (uyanış − 30 dk … uyanış) içindeki son döngü sonuna kurulur; yoksa pencere sonuna. Ekranda "tahmini" yazar. Ayarlar'dan ve Uyku modu boş ekranından kapatılır. |
| Uyku sesleri | `/sounds` | Uyku müziği, Piyano, Uyku döngüsü, Lo-fi (`assets/sounds/*.mp3`, döngüde çalar). Zamanlayıcı 15/30/60 dk/sürekli, sonunda 8 sn kısılarak durur. Rutin kartından ve Uyku modundan açılır. |
| 4-7-8 nefes | `/breathe` | 4 sn al, 7 sn tut, 8 sn ver; 4 tur. Bitince rutindeki nefes adımı işaretlenir. Hareket azaltmada daire büyümez. |
| Rüya günlüğü (Kaydet) | Kaydet ekranı | Etkenlerin altında serbest not (en çok 1000 karakter), altında "Rüya türü" (4 `ChoicePill`, tek seçim; seçiliye yeniden dokununca kalkar) ve "Rüyada ne hissettin?" (6 `ChoicePill`, çoklu) `Wrap`'leri; hepsi kayıtla saklanır ve "Kaydedildi" karşılaştırmasına girer. Kaydedilmiş notu olan gecede `LinkButton` "Rüyanı yorumla" → `/dreams/:night`. |
| Seriler ve rozetler | `/badges` + Bugün kartı | Seri: hedef süreye ulaşılan ardışık geceler (dün gecenin kaydı henüz yoksa önceki geceden sayılır). 11 rozet kayıtlardan hesaplanır; yalnızca "görüldü" listesi saklanır, yeni rozet Bugün'de işaretlenir. |
| Hedef ayarları | `/goals` | Hedef süre, hedef yatış, hafta sonu esnekliği (0/30/60/90/120 dk; cuma ve cumartesi geceleri yatış ve uyanış kayar). Hatırlatıcı her gece için ayrı haftalık bildirim; alarm, Bugün önerisi ve rutin de geceye göre hedefi kullanır. |
| Premium | `/premium` | Ücretsiz/Premium karşılaştırma listesi, fiyat placeholder'ı ("Fiyat mağaza bağlanınca gösterilecek"), release'te pasif "Yakında" butonu, debug'da "Premium'u dene (geliştirici)". `PremiumGate`: kilitli içerik `surfaceMuted` örtü + kilit ikonu + "Premium ile aç". |
| Uyku sağlığı | `/health` + Bugün kartı | `healthSnapshotProvider` (`sleepLogProvider` + ayarlar + `todayProvider`), saf fonksiyonlar `features/health/domain/health_snapshot.dart`. Üstte tek halkalı `HealthScoreRing` (`SleepRingChart`, `AppSizes.healthRing` 200; bant rengi 70+ sage, 50–69 honey, <50 ember; merkezde skor + bant etiketi) → Uyku borcu / Düzenlilik (SRI) / Sosyal jetlag kartları (nokta + değer + kısa açıklama; veri azsa "Daha fazla kayıt gerekli") → "Ayrıntılı analiz" `PremiumGate`: bileşen dökümü (puan/max çubukları), 30 gecelik skor bar grafiği (`fl_chart`, bant renkli), 2–3 kural tabanlı öneri → "Uyku sağlığı kontrolünü yap" kartı (son sonuç tarihi) → "Bu skor tahminidir, tıbbi değerlendirme değildir." 14 gecede 3'ten az kayıtta `EmptyState`. Borç gece sırasıyla işlenir, sıfırın altına inmez. Bugün kartı (`HealthSummaryCard`) seri kartının altında. Formüller ISKELET.md §5. |
| Sağlık kontrolü | `/health/check` | Kendi yazdığımız 6 soru (`HealthQuestion`), her biri 4 `ChoicePill` (Hiç / Bazen / Sık / Neredeyse her gece = 0–3). Hepsi cevaplanmadan "Sonucu gör" %40 opak. Sonuç aynı ekranda: bayrak kartları (honey tint, gözlem dili + "Bir uzmana danışmayı düşün.") ya da "Belirgin bir işaret yok" kartı, `surfaceMuted` "Bu bir tanı değildir" notu (soru ve sonuç görünümünde), "Kontrolü yeniden yap". Son sonuç `health.check.v1`'de (`healthCheckProvider`). Ücretsiz; hastalık adı kullanılmaz. |
| Rüya günlüğü (liste) | `/dreams` sekmesi (`DreamsScreen`, `TabPage`) | Alt paneldeki 5. sekme; Ayarlar → Uyku → "Rüya günlüğü" `go` ile sekmeye geçer. En üstte `DreamInterpretCard` (honey ikon dairesi, kısa açıklama, `PrimaryPillButton` "Başla" → `/dreams/interpret`), altında `DreamInsightsCard` (tamamı `PremiumGate`) → arama alanı (Kaydet'teki not alanı görünümünde; `normalizeTr` ile TR büyük/küçük harf duyarsız, notta geçen metni süzer) → tür filtresi (`ChoicePill` `Wrap`: Tümü/Normal/Berrak/Kabus/Tekrarlayan) → "N rüya notu" → satırlar (tarih + tür etiketi `DreamTag`, notun ilk 2 satırı, chevron; dokununca `/dreams/:night`). Liste `dreamJournal()` ile: yalnız notu olan geceler, yeniden eskiye. Hiç not yoksa `EmptyState` (+ "Uykunu kaydet"); süzgeç boş dönerse "Sonuç yok". Ücretsiz. |
| Rüya yorumu | `/dreams/:night` (`DreamDetailScreen`) | Üst satır "d MMMM y, EEEE gecesi", başlık "Rüyan" → tür + duygu etiketleri → notun tamamı → "YORUM": `readDream(entry)` sembolleri; ücretsizde ilk sembol kartı açık, kalanlar + genel tema `PremiumGate(preview:)` ile. Sembol yoksa "Bu notta sözlükteki bir sembol bulamadık" + tema (premium). Kabusta sakinleştirici "Kabustan sonra" kartı (ücretsiz; "Rüyanın sonunu kendi istediğin gibi yeniden yazmayı dene"). Her durumda "Rüya yorumları eğlence ve öz-yansıtma içindir; bilimsel veya tıbbi değildir." → "Sorularla yorumla" (`AppRoutes.dreamInterpretNight`) → "Notu düzenle" → `AppRoutes.logNight`. Gece/not yoksa `EmptyState`. Sözlük `features/dreams/domain/dream_symbols.dart` (77 sembol; `keywords` kelime başı kökler, `words` tam kelime, `excludes` istisna kökler; çok kelimeli anahtar ardışık kelimeyle eşleşir). Sembol başlık/yorumları ve tema cümleleri (`DreamThemes`) **alan verisi** olarak domain'de durur (`AppStrings`'te değil); ekran metinleri `AppStrings` `// Rüya` bölümündedir. Dil yansıtıcı ve temkinlidir; kehanet/sağlık iddiası yok. |
| Rüya içgörüleri | `/dreams` kartı | `computeDreamInsights(entries, today)` (`dreamInsightsProvider`): son 90 gece (dün dahil) rüyalı (not/tür/duygu) geceler; en sık 5 sembol (gece sayısı azalan, eşitlikte sözlük sırası); kabus oranı (türü girilmiş rüyalar içinde) ve kabus gecelerinin ortalama süresi vs diğer rüyalı geceler — kabus ve diğer tarafta en az 3 gece yoksa gösterilmez ("…en az 3 gece gerekli"); kabus gecelerinde en az 3 kez işaretlenen en sık etken. "Karşılaştırmadır, neden-sonuç göstermez." notu. Premium. |
| Rüya yorumu (sorulu) | `/dreams/interpret` (`DreamInterpretScreen`) | `FullPage` + `StepProgress` (7 segment). Adım 0: rüya notu (Kaydet not alanı görünümü, en çok 1000 karakter) + opsiyonel tür `ChoicePill`'leri + "Günlükten seç" (notu olan son 5 gece, `OptionCard`); `?night=` verilirse o gecenin notu/türü/baskın duygusu yüklenir. Adım 1–6 tek soru, `OptionCard` seçenekleri: baskın duygu, uyanınca his, kontrol, tanıdık kişiler (çoklu + "Hiçbiri"), yaşam teması, tekrar. "İleri" cevapsızken (adım 0'da not boşken) pasif; başlıktaki geri önceki adıma döner, cevaplar korunur. Geçiş `AnimatedSwitcher` (solma + 16px, `AppMotion.pageTransition`; hareket azaltmada anında). Sonuç: Genel tema, Duygu ve yaşam bağlantısı, Kendine sorabileceklerin (2–3), Küçük bir öneri (yeniden yazma / 4-7-8 nefes → `/breathe` / akşam kapanışı → `/routine` / not etmeye devam / iyi hissi taşı) ücretsiz; "Semboller ve cevapların" ve "Uykunla ilişkisi" (`dreamInsightsProvider`, en az 3 rüyalı gece yoksa "…gerekli") `PremiumGate`. Uyarı metni her zaman görünür. "Geceye kaydet"/"Dün geceye kaydet": o gecenin `SleepEntry`'sinde not, tür ve baskın duygu güncellenir (`SleepLog.save`); dün gece kaydı yoksa yeni kayıt açılmaz, Kaydet ekranına bağlantı gösterilir. Kaydetmeden çıkılırsa hiçbir şey saklanmaz (`dreamInterviewProvider` autoDispose). Motor `inferDream()` (`dreams/domain/dream_interview.dart`) saf ve deterministiktir; şablonlar `DreamInterviewTexts`'te alan verisidir. |
| Dışa aktarma | Ayarlar → Veri | Premium. "CSV olarak kopyala": `entriesToCsv` (`features/settings/domain/csv_export.dart`) tüm kayıtları panoya kopyalar, `showAppToast` ile "Kopyalandı". Başlık `gece,yatis,uyanis,sure_dk,uyanis_hissi,etkenler,ruya_turu,not,dalma_dk,uyanma_sayisi,uyanik_dk,verim,evre_kaynagi`; geceye göre artan, yerel ISO 8601 (`2026-09-24T23:15`), etkenler `;` ile, RFC 4180 kaçırma, `
`. Premium değilse satır "Premium" değeri + kilit ikonuyla `/premium`a gider; kayıt yoksa "Kayıt yok" ve pasif. |
| Enerji planı | `/energy` + Bugün kartı | `energyTodayProvider` → `energyForToday` (`features/energy/domain/energy_today.dart`): dün gecenin kaydı varsa uyanış ve TST ondan, yoksa hedef uyanış/süre (ekranda "Dün gecenin kaydı yok…" notu); borç `computeSleepDebt` (14 gece); hedef yatış `bedtimeFor(bugün)`, 12:00'den önceki saat ertesi güne. Saf `computeEnergyCurve` (`energy_curve.dart`, sabitler `EnergyRules`): S = 1 − (1 − S0)·e^(−t/18), S0 = 0,15 + 0,06·son gece eksiği (sa) + 0,02·borç (sa), en çok 0,7; C = 0,5·cos(2π(t − 10,5)/24) − 0,45·cos(2π(t − 7,5)/12); enerji = C − S, sabit −1,2…0,6 aralığından 0–100'e. 15 dk adım, uyanıştan hedef yatışa. Düşüş: uyanıştan 4–10 sa sonra başlayan en düşük 2 sa; zirveler: düşüşten önce ve sonra en yüksek 2 sa (düşüşten ≥ 3 puan yüksekse; hiçbiri değilse en yüksek pencere). Son kafein = yatış − 8 sa; şekerleme = düşüş başı, 20 dk (borç < 60 dk ise "gerekmeyebilir"); sakinleşme = yatış − 2 sa … yatış. Ekran: `PremiumGate(preview: EnergyNextCard(linked: false))` içinde `fl_chart` çizgi (tek seri `espressoSoft`, zirve/düşüş `surfaceMuted` dikey bantlar, şimdi kesikli `goalLine`, `GrowIn`) + saat çizelgesi kartları (deep daire + krem ikon); "Bu bir tahmindir…" notu her zaman. Bugün'de sağlık kartının altında ücretsiz `EnergyNextCard` ("Sıradaki: Zirve 10:30 – 12:30" / "Şimdi: …"; hepsi geçtiyse sakinleşme, o da geçtiyse gizli). |
| Uyku penceresi koçu | `/coach` + Uyku sağlığı kartı + Ayarlar → Uyku | `coachProvider` (`CoachPlan`: başlangıç günü, sabit uyanış dakikası, haftalık pencere geçmişi; `LocalCoachRepository` `coach.v1`, bozuk veri null). Başlat: pencere = son 7 gecenin ortalama TST'si, 15 dk'ya yuvarlı, 360…hedef aralığına kırpılı (`startingWindow`); uyanış = ayarlardaki uyanış. Hafta N = geçmiş uzunluğu; 7 gün dolunca "Haftayı değerlendir" → `reviewWeek` (son 7 gecede verimli gece < 5 → öneri yok; ort. ≥ 90 → +15, 85–89 → aynı, < 85 → −15; 360…hedef) → "Yeni haftayı başlat" yeni pencereyi ekler; 6. hafta da bitince "Program tamamlandı". Önerilen yatış = uyanış − pencere (ayarları değiştirmez). Ekran: tanıtım, "Nasıl çalışır?" ve uyarı ("Bu program bir tedavi değildir…") ücretsiz ve her zaman görünür; başlangıç kartı / aktif program (büyük saatli pencere, haftalık kontrol, 7 gecelik verim çubukları `GrowIn`, eksik sabah günlüğü → `AppRoutes.logNight`) `PremiumGate`; "Programı durdur" onay sayfasıyla. |
| Durumlar | Özet · boş/yükleniyor/hata | Boş: track'ler + ay ikonu + "İlk uykunu kaydet" + CTA. Yükleniyor: `surfaceMuted` bloklar, opaklık nabzı. Hata: sakin dil + outline "Tekrar dene". |
| Bileşen Galerisi | Bileşen Galerisi sayfası | `/debug/gallery`: Halka / Kontrol / Fan / Renk / Ölçü sekmeleri, light + dark. |

## 9. Erişilebilirlik

- Dokunma hedefleri ≥ 44×44 pt (Android'de 48dp tercih edilir).
- Metin kontrastı ≥ 4.5:1 (24pt üstü ≥ 3:1).
- Her ikon-only butonda `Semantics(label)` bulunur.
- Grafiklerde özet `Semantics` bulunur ("Toplam 8,25 saat, REM 2,14 saat…").
- `textScaler` 1.3'te taşma olmaz. Gerekirse satırlar sarılır, sayılar `FittedBox` ile küçülür.
- Hold-to-confirm için `Semantics(onLongPress:)` ve ekran okuyucu için alternatif onay eylemi tanımlanır.
- Hareket azaltma ayarına uyulur (bkz. 5.7).

## 10. Metinler

- Tüm kullanıcı metinleri `lib/core/strings/app_strings.dart` içindeki `AppStrings` sınıfındadır; widget'ta `AppStrings.of(context)`, context yoksa `AppStrings.instance`.
- Üye adlandırması `ekran_öğe` biçimindedir: `summary_title`, `summary_trackCta`, parametreli olanlar metot (`quality_delta(...)`).
- Süre metinleri: `{hours}s {minutes}dk` biçimi `duration_hm` gibi metotlardadır.
- Uzun metinler `textScaler` 1.3'te taşmamalı.

## 11. Doğrulama

Domain, provider, router ve widget testleri `test/` altındadır (golden test yok).

```sh
flutter pub get
flutter run              # ilk açılışta Kurulum gelir
flutter analyze
flutter test
```

- `pubspec.yaml`: `path_provider_android` 2.2.x'e sabitlenmiştir (2.3+ NDK 28.2 indirtir). Kaldırmadan önce sor.
- Android `minSdk = maxOf(26, flutter.minSdkVersion)` (`health`/Health Connect API 26 ister); `MainActivity` `FlutterFragmentActivity`'dir (Health Connect izin sözleşmesi). iOS dağıtım hedefi 15.0 (`health`), HealthKit yetkisi `ios/Runner/Runner.entitlements` (`CODE_SIGN_ENTITLEMENTS`).
- Uyku sesi eklemek için dosyayı `assets/sounds/` altına koy ve `lib/features/sounds/domain/sleep_sound.dart` içindeki `SleepSound`'a ekle. (`tool/generate_sounds.py` eski WAV gürültü üreticisidir; mevcut MP3'leri üretmez.)
- Uygulama ikonu `python tool/generate_icon.py` ile üretilir (Pillow): Android legacy + adaptive + monochrome, iOS, web. İkonu değiştirmek için PNG'leri elle düzenleme, scripti değiştirip yeniden çalıştır.

1. `flutter analyze` **0 uyarı** vermeli (`very_good_analysis`); `flutter test` geçmeli.
2. Sabit değer taraması:
   - `grep -rn "Color(0x" lib/ | grep -v core/theme` → **boş** olmalı.
   - `grep -rnE "Text\('[^']" lib/features` → **boş** olmalı (`AppStrings` dışı string).

## 12. Çalışma biçimi (ajanlar için)

- Önce bu dosyayı oku, sonra ilgili feature klasörünü.
- Yeni token gerekiyorsa önce `core/theme`e ve bu dosyaya ekle, sonra kullan.
- Ekranları bitirmeden önce Bileşen Galerisi'nde bileşeni göster; onay sonrası ekrana geç.
- Küçük, odaklı değişiklikler yap. Sorulmadan yeniden tasarım yapma.
- Commit mesajları: `feat(summary): …`, `fix(theme): …`.
