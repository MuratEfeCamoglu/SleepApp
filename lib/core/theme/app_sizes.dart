/// Bileşen ölçüleri. Dokunma hedefleri ≥ 44 pt (CLAUDE.md §9).
abstract final class AppSizes {
  static const double touch = 44;
  static const double iconButton = 44;
  static const double iconButtonLarge = 56;
  static const double icon = 20;
  static const double iconSmall = 16;
  static const double iconNav = 22;
  static const double iconCenter = 24;
  static const double iconStep = 18;
  static const double dot = 10;
  static const double dotSmall = 8;
  static const double rowDot = 12;
  static const double outlineStroke = 1.5;
  static const double buttonHeight = 56;
  static const double holdButtonHeight = 64;
  static const double holdRing = 22;
  static const double segmentHeight = 40;
  static const double chipHeight = 40;
  static const double moodChipHeight = 44;
  static const double badgeHeight = 32;
  static const double badgeHeightSmall = 28;
  static const double qualityRowHeight = 48;
  static const double qualityValueWidth = 44;
  static const double routineStepMinHeight = 64;
  static const double checkCircle = 26;
  static const double checkStroke = 2;
  static const double checkIcon = 14;
  static const double switchWidth = 52;
  static const double switchHeight = 32;
  static const double switchKnob = 26;
  static const double switchHitWidth = 60;
  static const double progressBar = 8;
  static const double tipIcon = 40;
  static const double settingsRow = 60;
  static const double settingsIcon = 36;
  static const double settingsDividerIndent = 66;
  static const double divider = 1;
  static const double navContent = 72;
  static const double navItem = 56;
  static const double navMinBottom = 24;
  static const double centerAction = 64;
  static const double centerActionRing = 4;
  static const double centerActionLift = 30;
  static const double todayRing = 240;
  static const double trackRing = 300;
  static const double onboardingRing = 150;
  static const double trendChart = 208;
  static const double trendLabelArea = 22;
  static const int goalDash = 5;
  static const double goalLineWidth = 1.5;
  static const double fanWidth = 342;
  static const double fanHeight = 234;
  static const double progressSegment = 6;
  static const double pickerHeight = 200;
  static const double pickerRow = 52;
  static const double pickerColumn = 76;
  static const double pickerBandWidth = 220;
  static const double emptyIcon = 28;
  static const double emptyIconCircle = 64;
  static const double sheetHandleWidth = 40;
  static const double sheetHandleHeight = 4;
  static const double maxContentWidth = 520;

  /// Premium karşılaştırma tablosunda Ücretsiz/Premium kolon genişliği.
  static const double compareColumn = 72;

  /// Uyku sağlığı skor halkası.
  static const double healthRing = 200;

  /// Uyku sağlığı 30 gecelik skor grafiği yüksekliği ve çubuk genişliği.
  static const double healthChart = 120;
  static const double healthBar = 6;

  /// Yükleniyor iskeleti yükseklikleri (kart / orta kart / liste satırı).
  static const double skeletonCard = 160;
  static const double skeletonMedium = 120;
  static const double skeletonRow = 88;

  /// Hipnogram satır yüksekliği (4 satır: Uyanık, REM, Hafif, Derin) ve
  /// satır içindeki blok oranı.
  static const double hypnogramRow = 28;
  static const double hypnogramBlock = 0.62;

  /// Hareket grafiği (dakikalık sayım) yüksekliği.
  static const double movementChart = 64;

  /// Enerji planı eğrisi: grafik yüksekliği, çizgi kalınlığı, yumuşatma.
  static const double energyChart = 160;
  static const double energyLine = 3;
  static const double energyCurveSmoothness = 0.3;

  /// Uyku penceresi koçu: 7 gecelik verim grafiği ve çubuk genişliği.
  static const double coachChart = 96;
  static const double coachBar = 18;
}
