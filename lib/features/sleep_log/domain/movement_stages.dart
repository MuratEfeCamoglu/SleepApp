import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

typedef _R = MovementStageRules;

/// Hipnogramda bir dakikanın evresi.
enum SleepStage { awake, light, deep, rem }

/// Hareket tahmininin eşikleri. Değerler bir dakikadaki "hareket sayısı"
/// (activity count) ölçeğindedir: ~10 Hz örneklemede ivme büyüklüğünün bir
/// önceki örnekten farkı eşiği aşan örnek sayısı (en çok ~600/dk).
abstract final class MovementStageRules {
  /// Kayıt dışı dakika (uygulama arka plandaydı, sensör yoktu).
  static const unknown = -1;

  /// Bundan az geçerli dakika varsa tahmin yapılmaz (eski tahmine düşülür).
  static const minValidMinutes = 60;

  /// Cole-Kripke benzeri pencere: t−4 … t+2 dakikalarının ağırlıkları.
  static const windowWeights = [1, 1, 1, 1, 2, 1, 1];

  /// Penceredeki ilk ağırlığın t'ye uzaklığı.
  static const windowBefore = 4;

  /// Ağırlıklı ortalama bunu aşarsa dakika uyanık sayılır.
  static const wakeThreshold = 12.0;

  /// Tek başına bu kadar hareket her zaman uyanıktır ("büyük hareket").
  static const bigMoveCount = 100;

  /// Webster: en az [shortWakeRun] dk uyanıktan sonraki [shortWakeTail] dk
  /// ve en az [longWakeRun] dk uyanıktan sonraki [longWakeTail] dk uyanık.
  static const shortWakeRun = 4;
  static const shortWakeTail = 1;
  static const longWakeRun = 10;
  static const longWakeTail = 3;

  /// İki uyanık arasında kalan en çok bu uzunluktaki uyku adacığı uyanıktır.
  static const maxSleepIsland = 3;

  /// Döngü uzunluğu; döngüler ilk uyku dakikasından başlar.
  static const cycleMinutes = 90;

  /// "Sakin" dakika: hareket sayısı en çok bu.
  static const quietMaxCount = 2;

  /// Derin uyku adayı: kesintisiz en az bu kadar sakin uyku dakikası.
  static const deepMinRun = 10;

  /// Döngü başına derin uykunun, döngüdeki uyku dakikalarına oranı tavanı
  /// (1., 2., 3. döngü; sonrasında derin yok).
  static const deepCycleCap = [0.45, 0.35, 0.15];

  /// REM penceresi: döngünün sonundaki bu oran (1., 2., 3., 4., 5.+ döngü).
  static const remWindowShare = [0.10, 0.15, 0.25, 0.35, 0.40];

  /// REM dakikası: hareket en çok bu (düşük ama mikro harekete izin verir).
  static const remMaxCount = 8;

  /// REM için ± bu kadar dakika içinde en az bir mikro hareket
  /// (1 … [remMaxCount]) bulunmalı; tamamen kıpırtısız bölüm REM sayılmaz.
  static const remMicroRadius = 5;
}

/// Dakika dakika evre dizisi ve özeti.
@immutable
class Hypnogram {
  const Hypnogram({
    required this.minutes,
    required this.stages,
    required this.latencyMinutes,
    required this.wasoMinutes,
    required this.awakenings,
  });

  /// Kayıt başından itibaren her dakika; `null` = bilinmiyor.
  final List<SleepStage?> minutes;

  /// Uyku dakikalarının evre toplamları; toplamı [totalSleepMinutes].
  final SleepStages stages;

  /// İlk uyku dakikasından önceki uyanık dakikalar.
  final int latencyMinutes;

  /// İlk uyku dakikasından sonraki tüm uyanık dakikalar (sabah yatakta
  /// kalınan süre dahil).
  final int wasoMinutes;

  /// İlk ve son uyku dakikası arasındaki uyanık bölüm sayısı.
  final int awakenings;

  int get totalSleepMinutes => stages.total;

  int get validMinutes => minutes.where((m) => m != null).length;

  @override
  bool operator ==(Object other) =>
      other is Hypnogram &&
      listEquals(other.minutes, minutes) &&
      other.stages == stages &&
      other.latencyMinutes == latencyMinutes &&
      other.wasoMinutes == wasoMinutes &&
      other.awakenings == awakenings;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(minutes),
    stages,
    latencyMinutes,
    wasoMinutes,
    awakenings,
  );
}

/// Dakikalık hareket sayılarından hipnogram tahmini. Saf ve deterministiktir;
/// ölçüm değildir, arayüzde "hareketten tahmini" diye sunulur.
///
/// 1. **Uyku/uyanık**: her dakika için `D = Σ w_i·c_{t+i} / Σw`
///    (i = −4…2, [MovementStageRules.windowWeights]); `D > wakeThreshold`
///    veya dakika tek başına en az `bigMoveCount` ise uyanık. Bilinmeyen ve
///    dizi dışı komşular ortalamaya girmez (Σw yalnız bilinenlerle).
/// 2. **Webster yeniden puanlama**: ≥4 dk uyanıktan sonraki ilk 1 dk, ≥10 dk
///    uyanıktan sonraki ilk 3 dk uyanık; iki uyanık arasındaki ≤3 dk uyku
///    adacıkları uyanık. Bilinmeyen dakikalar zinciri keser.
/// 3. **Evreler**: döngüler ilk uyku dakikasından 90'ar dk. 1–3. döngüde
///    ≥10 dk kesintisiz sakin (≤2) uyku blokları, döngü tavanına kadar
///    derin. Her döngünün sonundaki pencerede (`remWindowShare`, sonraki
///    döngülerde büyür) düşük hareketli (≤8) ve ±5 dk içinde mikro hareket
///    görülen uyku dakikaları REM. Kalan uyku dakikaları hafif.
abstract final class MovementStageEstimator {
  /// [counts]: dakika başına hareket sayısı, `-1` bilinmiyor. Geçerli dakika
  /// [MovementStageRules.minValidMinutes]'tan azsa ya da hiç uyku dakikası
  /// çıkmazsa null.
  static Hypnogram? estimate(List<int> counts) {
    final n = counts.length;
    final valid = counts.where((c) => c >= 0).length;
    if (valid < _R.minValidMinutes) return null;

    // 1. Uyku/uyanık puanı (null = bilinmiyor). Ortalama yalnız bilinen
    // komşularla alınır: dizi başı/sonu ve kayıt boşlukları "hareketsiz"
    // sayılmaz (sürekli hareketli gecede ilk dakikalar uyku çıkmasın).
    final scored = List<bool?>.generate(n, (t) {
      if (counts[t] < 0) return null;
      var d = 0;
      var weights = 0;
      for (var i = 0; i < _R.windowWeights.length; i++) {
        final j = t + i - _R.windowBefore;
        if (j < 0 || j >= n || counts[j] < 0) continue;
        d += _R.windowWeights[i] * counts[j];
        weights += _R.windowWeights[i];
      }
      return d / weights > _R.wakeThreshold || counts[t] >= _R.bigMoveCount;
    });

    // 2a. Webster: uzun uyanıklıktan sonraki ilk uyku dakikaları uyanık.
    final awake = [...scored];
    var run = 0;
    var tail = 0;
    for (var t = 0; t < n; t++) {
      final s = scored[t];
      if (s == null) {
        run = 0;
        tail = 0;
      } else if (s) {
        run++;
      } else {
        if (run > 0) {
          tail = run >= _R.longWakeRun
              ? _R.longWakeTail
              : run >= _R.shortWakeRun
              ? _R.shortWakeTail
              : 0;
          run = 0;
        }
        if (tail > 0) {
          awake[t] = true;
          tail--;
        }
      }
    }

    // 2b. Uyanıklar arasındaki kısa uyku adacıkları uyanık.
    var t = 0;
    while (t < n) {
      if (awake[t] != false) {
        t++;
        continue;
      }
      final start = t;
      while (t < n && awake[t] == false) {
        t++;
      }
      final before = start > 0 && awake[start - 1] == true;
      final after = t < n && awake[t] == true;
      if (before && after && t - start <= _R.maxSleepIsland) {
        for (var i = start; i < t; i++) {
          awake[i] = true;
        }
      }
    }

    final stages = <SleepStage?>[
      for (final a in awake)
        switch (a) {
          null => null,
          true => SleepStage.awake,
          false => SleepStage.light,
        },
    ];
    final onset = awake.indexOf(false);
    // Hiç uyku dakikası yoksa (telefon elde/yatak dışında, sürekli
    // hareket) "0 dk uyku" kaydetmek yerine tahmin yapılmaz; kayıt eski
    // tahmine düşer ve hipnogram çizilmez.
    if (onset < 0) return null;
    final lastSleep = awake.lastIndexOf(false);

    bool isSleep(int i) => i >= 0 && i < n && awake[i] == false;
    bool isMicro(int i) =>
        i >= 0 && i < n && counts[i] >= 1 && counts[i] <= _R.remMaxCount;

    // 3. Döngüler.
    for (
      var k = 0, start = onset;
      start <= lastSleep;
      k++, start += _R.cycleMinutes
    ) {
      final end = math.min(start + _R.cycleMinutes, lastSleep + 1);
      var sleepCount = 0;
      for (var i = start; i < end; i++) {
        if (isSleep(i)) sleepCount++;
      }

      if (k < _R.deepCycleCap.length) {
        final cap = (_R.deepCycleCap[k] * sleepCount).floor();
        var deep = 0;
        var i = start;
        while (i < end && deep < cap) {
          if (!isSleep(i) || counts[i] > _R.quietMaxCount) {
            i++;
            continue;
          }
          final runStart = i;
          while (i < end && isSleep(i) && counts[i] <= _R.quietMaxCount) {
            i++;
          }
          if (i - runStart >= _R.deepMinRun) {
            for (var j = runStart; j < i && deep < cap; j++) {
              stages[j] = SleepStage.deep;
              deep++;
            }
          }
        }
      }

      final share =
          _R.remWindowShare[math.min(k, _R.remWindowShare.length - 1)];
      final windowStart = end - (share * (end - start)).round();
      for (var i = windowStart; i < end; i++) {
        if (stages[i] != SleepStage.light || counts[i] > _R.remMaxCount) {
          continue;
        }
        var micro = false;
        for (var j = i - _R.remMicroRadius; j <= i + _R.remMicroRadius; j++) {
          if (isMicro(j)) {
            micro = true;
            break;
          }
        }
        if (micro) stages[i] = SleepStage.rem;
      }
    }

    var deep = 0;
    var rem = 0;
    var light = 0;
    var latency = 0;
    var waso = 0;
    var awakenings = 0;
    for (var i = 0; i < n; i++) {
      switch (stages[i]) {
        case null:
          break;
        case SleepStage.deep:
          deep++;
        case SleepStage.rem:
          rem++;
        case SleepStage.light:
          light++;
        case SleepStage.awake:
          if (i < onset) {
            latency++;
          } else {
            waso++;
            if (i < lastSleep && stages[i - 1] != SleepStage.awake) {
              awakenings++;
            }
          }
      }
    }
    return Hypnogram(
      minutes: stages,
      stages: SleepStages(deep: deep, rem: rem, light: light),
      latencyMinutes: latency,
      wasoMinutes: waso,
      awakenings: awakenings,
    );
  }
}

/// Hareketten çıkan hipnogramı kayda işler: evre kaynağı `movement`,
/// toplamlar saklanır. Kullanıcı sabah günlüğü girmediyse dalma, uyanma
/// sayısı ve uyanık süre de hareketten doldurulur
/// ([SleepEntry.diaryFromMovement]). Sağlık uygulamasından gelen kayıt
/// (ISKELET V9: `health` > `movement`) değiştirilmeden döner.
SleepEntry applyMovement(SleepEntry entry, Hypnogram hypnogram) {
  if (entry.stageSource == StageSource.health) return entry;
  final withSource = entry.copyWith(
    stageSource: StageSource.movement,
    measuredStages: hypnogram.stages,
  );
  // Kullanıcının elle girdiği günlük korunur; daha önce hareketten
  // doldurulmuş değerler yeni hareketle yeniden hesaplanır.
  if (entry.hasUserDiary) return withSource;
  return withSource.copyWith(
    latencyMinutes: hypnogram.latencyMinutes,
    awakenings: hypnogram.awakenings,
    wasoMinutes: hypnogram.wasoMinutes,
    diaryFromMovement: true,
  );
}
