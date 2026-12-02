import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Enerji planı sabitleri (ISKELET.md F12).
///
/// Model iki süreçlidir (Borbély'nin iki süreç modelinin sadeleştirilmiş
/// hâli); saatler uyanıştan itibaren `t` (sa) ile yazılır:
///
/// - **Process S** (uyku baskısı): uyanıkken üstel artar,
///   `S(t) = 1 − (1 − S0)·e^(−t/τ)`, `τ = [pressureTauHours]`. Başlangıç
///   değeri `S0`, dinlenmiş bir sabahta [basePressure]; son gecenin hedefe
///   göre eksiği saat başına [deficitPressurePerHour], uyku borcu saat başına
///   [debtPressurePerHour] ekler ve [maxStartPressure]'da durur.
/// - **Process C** (vücut saati): uyanıştan [circadianPeakHours] sonra tepe
///   yapan 24 sa kosinüs (ağırlık [circadianWeight]) + uyanıştan
///   [dipHours] sonra en düşüğe inen 12 sa ikinci harmonik (ağırlık
///   [dipWeight]; öğleden sonra düşüşü).
///
/// Ham enerji `C − [pressureWeight]·S`, sabit [rawFloor]…[rawCeil] aralığından
/// 0–100'e doğrusal taşınır ve kırpılır. Normalleştirme sabit olduğu için borç
/// arttıkça eğri gerçekten aşağı iner (eğri başına min–max yapılmaz).
abstract final class EnergyRules {
  /// Eğri adımı (dk).
  static const stepMinutes = 15;

  /// Eğri en çok bu kadar sürer (dk).
  static const int maxSpanMinutes = 24 * 60;

  /// Hedef yatış uyanıştan sonra değilse varsayılan uyanık süre (dk).
  static const int fallbackSpanMinutes = 16 * 60;

  /// Process S zaman sabiti (sa).
  static const pressureTauHours = 18.0;

  /// Dinlenmiş sabahta uyku baskısı.
  static const basePressure = 0.15;

  /// Son gecenin hedefe göre eksiği: eksik saat başına baskı.
  static const deficitPressurePerHour = 0.06;

  /// Uyku borcu: borç saati başına baskı.
  static const debtPressurePerHour = 0.02;

  /// Başlangıç baskısının üst sınırı.
  static const maxStartPressure = 0.7;

  static const pressureWeight = 1.0;

  /// 24 sa kosinüsün tepesi (uyanıştan saat).
  static const circadianPeakHours = 10.5;
  static const circadianWeight = 0.5;

  /// İkinci harmonik (12 sa) düşüşünün en derin anı (uyanıştan saat).
  static const dipHours = 7.5;
  static const dipWeight = 0.45;

  /// Ham değerin 0 ve 100'e karşılık gelen sınırları.
  static const rawFloor = -1.2;
  static const rawCeil = 0.6;

  /// Zirve ve düşüş penceresi uzunluğu (dk).
  static const windowMinutes = 120;

  /// Düşüş penceresi bu aralıkta başlar (uyanıştan saat).
  static const dipSearchStartHours = 4;
  static const dipSearchEndHours = 10;

  /// Zirve sayılması için pencere ortalaması düşüşten en az bu kadar yüksek.
  static const minPeakRise = 3.0;

  /// Son kafein = hedef yatış − bu kadar saat.
  static const caffeineCutoffHours = 8;

  /// Şekerleme en çok bu kadar sürer (dk).
  static const napMaxMinutes = 20;

  /// Borç bu kadar dakikanın altındaysa şekerleme "gerekmeyebilir".
  static const napDebtThreshold = 60;

  /// Sakinleşme penceresi hedef yatıştan bu kadar saat önce başlar.
  static const windDownHours = 2;
}

/// Eğrideki bir nokta: zaman ve 0–100 enerji.
@immutable
class EnergyPoint {
  const EnergyPoint(this.time, this.value);

  final DateTime time;

  /// 0–100.
  final int value;

  @override
  bool operator ==(Object other) =>
      other is EnergyPoint && other.time == time && other.value == value;

  @override
  int get hashCode => Object.hash(time, value);

  @override
  String toString() => 'EnergyPoint($time, $value)';
}

enum EnergyWindowKind { peak, dip, nap, windDown }

/// Zaman aralığı: zirve, düşüş, şekerleme veya sakinleşme.
@immutable
class EnergyWindow {
  const EnergyWindow({
    required this.kind,
    required this.start,
    required this.end,
  });

  final EnergyWindowKind kind;
  final DateTime start;
  final DateTime end;

  bool contains(DateTime time) => !time.isBefore(start) && time.isBefore(end);

  @override
  bool operator ==(Object other) =>
      other is EnergyWindow &&
      other.kind == kind &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, start, end);

  @override
  String toString() => 'EnergyWindow($kind, $start – $end)';
}

/// Bugünün enerji tahmini ve saat çizelgesi; saklanmaz.
@immutable
class EnergyCurve {
  const EnergyCurve({
    required this.wake,
    required this.bedtime,
    required this.points,
    required this.peaks,
    required this.dip,
    required this.lastCaffeine,
    required this.nap,
    required this.napRecommended,
    required this.windDown,
  });

  final DateTime wake;

  /// Eğrinin bittiği hedef yatış.
  final DateTime bedtime;

  /// [wake]'ten [bedtime]'a 15 dk adımlı değerler.
  final List<EnergyPoint> points;

  /// Zamana göre sıralı 1 veya 2 zirve (sabah ve akşam).
  final List<EnergyWindow> peaks;

  /// Öğleden sonra düşüşü.
  final EnergyWindow dip;

  /// Hedef yatış − 8 sa.
  final DateTime lastCaffeine;

  /// Düşüşün başı, en çok 20 dk.
  final EnergyWindow nap;

  /// Uyku borcu ≥ 60 dk ise true; değilse şekerleme gerekmeyebilir.
  final bool napRecommended;

  /// Hedef yatış − 2 sa … hedef yatış.
  final EnergyWindow windDown;

  /// Gün içi ortalama enerji.
  double get average =>
      points.fold<int>(0, (sum, p) => sum + p.value) / points.length;

  /// Zirve ve düşüş pencereleri, başlangıca göre sıralı.
  List<EnergyWindow> get highlights =>
      [...peaks, dip]..sort((a, b) => a.start.compareTo(b.start));

  /// [now]'da süren ya da sıradaki zirve/düşüş; hepsi geçtiyse ve yatış
  /// gelmediyse sakinleşme; o da geçtiyse null.
  EnergyWindow? upcoming(DateTime now) {
    for (final w in highlights) {
      if (w.end.isAfter(now)) return w;
    }
    return windDown.end.isAfter(now) ? windDown : null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EnergyCurve &&
          other.wake == wake &&
          other.bedtime == bedtime &&
          listEquals(other.points, points) &&
          listEquals(other.peaks, peaks) &&
          other.dip == dip &&
          other.lastCaffeine == lastCaffeine &&
          other.nap == nap &&
          other.napRecommended == napRecommended &&
          other.windDown == windDown;

  @override
  int get hashCode => Object.hash(
    wake,
    bedtime,
    Object.hashAll(points),
    Object.hashAll(peaks),
    dip,
    lastCaffeine,
    nap,
    napRecommended,
    windDown,
  );
}

/// Uyanış anındaki uyku baskısı `S0` (bkz. [EnergyRules]).
double startPressure({
  required int sleepDebtMinutes,
  required int lastSleepMinutes,
  required int goalMinutes,
}) {
  final deficit = math.max(0, goalMinutes - lastSleepMinutes) / 60;
  final debt = math.max(0, sleepDebtMinutes) / 60;
  final s0 =
      EnergyRules.basePressure +
      EnergyRules.deficitPressurePerHour * deficit +
      EnergyRules.debtPressurePerHour * debt;
  return math.min(s0, EnergyRules.maxStartPressure);
}

/// Ham enerji (normalleştirmeden önce), uyanıştan [hours] saat sonra.
double rawEnergy(double hours, double s0) {
  final pressure =
      1 - (1 - s0) * math.exp(-hours / EnergyRules.pressureTauHours);
  final circadian =
      EnergyRules.circadianWeight *
      math.cos(2 * math.pi * (hours - EnergyRules.circadianPeakHours) / 24);
  final dip =
      EnergyRules.dipWeight *
      math.cos(2 * math.pi * (hours - EnergyRules.dipHours) / 12);
  return circadian - dip - EnergyRules.pressureWeight * pressure;
}

/// Bugünün enerji eğrisi: [wake]'ten [targetBedtime]'a 15 dk adımlı 0–100
/// değerler, zirve ve düşüş pencereleri, son kafein saati, şekerleme ve
/// sakinleşme pencereleri. Saf ve deterministiktir (bkz. [EnergyRules]).
EnergyCurve computeEnergyCurve({
  required DateTime wake,
  required DateTime targetBedtime,
  required int sleepDebtMinutes,
  required int lastSleepMinutes,
  required int goalMinutes,
}) {
  const step = EnergyRules.stepMinutes;
  var span = targetBedtime.difference(wake).inMinutes;
  if (span <= 0) span = EnergyRules.fallbackSpanMinutes;
  span = math.min(span, EnergyRules.maxSpanMinutes);
  // En az bir pencere sığsın.
  span = math.max(span, EnergyRules.windowMinutes);
  final bedtime = wake.add(Duration(minutes: span));
  final steps = span ~/ step;

  final s0 = startPressure(
    sleepDebtMinutes: sleepDebtMinutes,
    lastSleepMinutes: lastSleepMinutes,
    goalMinutes: goalMinutes,
  );
  const range = EnergyRules.rawCeil - EnergyRules.rawFloor;
  final points = <EnergyPoint>[
    for (var i = 0; i <= steps; i++)
      EnergyPoint(
        wake.add(Duration(minutes: i * step)),
        ((rawEnergy(i * step / 60, s0) - EnergyRules.rawFloor) / range * 100)
            .clamp(0, 100)
            .round(),
      ),
  ];

  // Pencere ortalamaları: i. pencere points[i] … points[i + w − 1].
  const w = EnergyRules.windowMinutes ~/ step;
  final lastStart = points.length - 1 - w;
  double avg(int i) {
    var sum = 0;
    for (var k = i; k < i + w; k++) {
      sum += points[k].value;
    }
    return sum / w;
  }

  EnergyWindow window(EnergyWindowKind kind, int i) => EnergyWindow(
    kind: kind,
    start: points[i].time,
    end: points[i].time.add(const Duration(minutes: EnergyRules.windowMinutes)),
  );

  /// [from]…[to] başlangıçlı pencerelerden en iyisi (eşitlikte ilki).
  int? best(int from, int to, {required bool highest}) {
    int? found;
    double? value;
    for (var i = math.max(0, from); i <= math.min(lastStart, to); i++) {
      final a = avg(i);
      if (value == null || (highest ? a > value : a < value)) {
        value = a;
        found = i;
      }
    }
    return found;
  }

  const perHour = 60 ~/ step;
  final dipIndex =
      best(
        EnergyRules.dipSearchStartHours * perHour,
        EnergyRules.dipSearchEndHours * perHour,
        highest: false,
      ) ??
      best(0, lastStart, highest: false)!;
  final dip = window(EnergyWindowKind.dip, dipIndex);
  final dipAvg = avg(dipIndex);

  // Sabah: düşüşten önce biten; akşam: düşüşten sonra başlayan pencereler.
  final morning = best(0, dipIndex - w, highest: true);
  final evening = best(dipIndex + w, lastStart, highest: true);
  final peaks = [
    for (final i in [morning, evening])
      if (i != null && avg(i) - dipAvg >= EnergyRules.minPeakRise)
        window(EnergyWindowKind.peak, i),
  ];
  if (peaks.isEmpty) {
    peaks.add(
      window(EnergyWindowKind.peak, best(0, lastStart, highest: true)!),
    );
  }

  final windDownStart = bedtime.subtract(
    const Duration(hours: EnergyRules.windDownHours),
  );
  return EnergyCurve(
    wake: wake,
    bedtime: bedtime,
    points: List.unmodifiable(points),
    peaks: List.unmodifiable(peaks),
    dip: dip,
    lastCaffeine: bedtime.subtract(
      const Duration(hours: EnergyRules.caffeineCutoffHours),
    ),
    nap: EnergyWindow(
      kind: EnergyWindowKind.nap,
      start: dip.start,
      end: dip.start.add(const Duration(minutes: EnergyRules.napMaxMinutes)),
    ),
    napRecommended: sleepDebtMinutes >= EnergyRules.napDebtThreshold,
    windDown: EnergyWindow(
      kind: EnergyWindowKind.windDown,
      start: windDownStart.isBefore(wake) ? wake : windDownStart,
      end: bedtime,
    ),
  );
}
