import 'package:flutter_test/flutter_test.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/track_sleep/data/movement_recorder.dart';

/// Elle hesaplanmış küçük dizilerle sınır testleri (Testçi, F11b).
///
/// Puan: D(t) = Σ w·c / Σw, pencere t−4…t+2, ağırlıklar 1,1,1,1,2,1,1
/// (Σw = 8). 13'lük kesintisiz blokta D = 13 > 12 yalnız pencere bloğun
/// tamamen içindeyse olur; pencere bir sıfıra değerse D ≤ 13·7/8 < 12.
/// Bu yüzden `100…100+L−1` aralığındaki 13'ler tam olarak `104…L+96`
/// dakikalarını (L − 6 dk) uyanık puanlar.
List<int> zeros(int n) => List<int>.filled(n, 0);

List<int> withBlock(int n, int from, int length, int value) {
  final c = zeros(n);
  for (var i = from; i < from + length; i++) {
    c[i] = value;
  }
  return c;
}

List<int> awakeIndices(Hypnogram h) => [
  for (var i = 0; i < h.minutes.length; i++)
    if (h.minutes[i] == SleepStage.awake) i,
];

List<int> range(int from, int to) => [for (var i = from; i <= to; i++) i];

void main() {
  Hypnogram est(List<int> c) => MovementStageEstimator.estimate(c)!;

  group('uyku/uyanık puanı', () {
    test('D eşiği: D = 12 uyku, D = 13 uyanık (eşik "büyüktür")', () {
      expect(awakeIndices(est(List.filled(120, 12))), isEmpty);
      // Sabit 13'te dizi kenarı da 13'tür (bilinmeyen komşu ortalamaya
      // girmez) → hiç uyku yok → tahmin yok (aşağıdaki karar testi).
      expect(MovementStageEstimator.estimate(List.filled(120, 13)), isNull);
    });

    test('tek dakika: 48 uyku, 49 uyanık (kendi ağırlığı 2)', () {
      // 2·48/8 = 12 → uyku; komşularda 48/8 = 6.
      expect(awakeIndices(est(zeros(300)..[150] = 48)), isEmpty);
      // 2·49/8 = 12,25 → yalnız 150 uyanık; ada/kuyruk yok.
      expect(awakeIndices(est(zeros(300)..[150] = 49)), [150]);
    });

    test('büyük hareket (≥100) tek başına uyanık; penceresi 7 dk', () {
      // 100/8 = 12,5: 148…154 pencere puanıyla uyanık (7 dk ≥ 4 → +1).
      final h = est(zeros(300)..[150] = MovementStageRules.bigMoveCount);
      expect(awakeIndices(h), range(148, 155));
    });
  });

  group('Webster yeniden puanlama sınırları', () {
    test('3 dk uyanık → kuyruk yok', () {
      final h = est(withBlock(300, 100, 9, 13));
      expect(awakeIndices(h), range(104, 106));
    });

    test('tam 4 dk uyanık → sonraki 1 dk uyanık', () {
      final h = est(withBlock(300, 100, 10, 13));
      expect(awakeIndices(h), range(104, 108));
      expect(h.minutes[109], isNot(SleepStage.awake));
    });

    test('9 dk uyanık → yalnız 1 dk kuyruk', () {
      final h = est(withBlock(300, 100, 15, 13));
      expect(awakeIndices(h), range(104, 113));
    });

    test('tam 10 dk uyanık → sonraki 3 dk uyanık', () {
      final h = est(withBlock(300, 100, 16, 13));
      expect(awakeIndices(h), range(104, 116));
      expect(h.minutes[117], isNot(SleepStage.awake));
    });

    test('-1 zinciri keser: bilinmeyen dakikadan sonra kuyruk yok', () {
      // 104…113 uyanık (10 dk); 114 bilinmiyor. Bilinmeyen komşu
      // ortalamaya girmediği için 112–113 yine uyanık; 115 kuyruk olmaz.
      final c = withBlock(300, 100, 16, 13)..[114] = MovementStageRules.unknown;
      final h = est(c);
      expect(awakeIndices(h), range(104, 113));
      expect(h.minutes[114], isNull);
      expect(h.minutes[115], SleepStage.light);
    });
  });

  group('kısa uyku adacığı (≤ 3 dk)', () {
    test('iki uyanık arasında 3 dk uyku → uyanık', () {
      // Puan: 100 (2·50/8) ve 104 (50 + 2·25)/8 uyanık; 101–103 uyku.
      final c = zeros(300)
        ..[100] = 50
        ..[104] = 25;
      final h = est(c);
      expect(awakeIndices(h), range(100, 104));
    });

    test('iki uyanık arasında 4 dk uyku → uyku kalır', () {
      // Puan: 100 ve 105…107 uyanık; 101–104 (4 dk) uyku.
      final c = zeros(300)
        ..[100] = 50
        ..[105] = 13
        ..[106] = 25
        ..[107] = 50;
      final h = est(c);
      expect(awakeIndices(h), [100, 105, 106, 107]);
      for (var i = 101; i <= 104; i++) {
        expect(h.minutes[i], isNot(SleepStage.awake), reason: 'dakika $i');
      }
    });

    test('baştaki uyku bölümü (öncesi uyanık değil) adacık sayılmaz', () {
      // 5: 2·50/8 uyanık; 0–4 uyku ama öncesi uyanık değil.
      final c = zeros(300)..[5] = 50;
      final h = est(c);
      expect(awakeIndices(h), [5]);
      expect(h.latencyMinutes, 0);
    });
  });

  group('dalma, WASO, uyanma sayısı ve toplamlar', () {
    // 300 dk: başta 20 dk 13 (dalma), ortada 16 dk 13, sonda 10 dk 13.
    // Baş: dizi dışı komşu ortalamaya girmez → 0…17 uyanık (18 ≥ 10)
    //      → 18…20 kuyruk → dalma 21 dk.
    // Orta: 204…213 uyanık + 214…216 kuyruk = 13 dk, 1 uyanma.
    // Son: 294…299 uyanık (6 dk), uyanma sayılmaz (son uykudan sonra).
    final c = withBlock(300, 0, 20, 13);
    for (var i = 200; i < 216; i++) {
      c[i] = 13;
    }
    for (var i = 290; i < 300; i++) {
      c[i] = 13;
    }
    final h = est(c);

    test('dalma = ilk uykudan önceki uyanık dakikalar', () {
      expect(h.latencyMinutes, 21);
      expect(h.minutes[20], SleepStage.awake);
      expect(h.minutes[21], isNot(SleepStage.awake));
    });

    test('WASO sabah yatakta kalınanı da sayar; uyanma yalnız arada', () {
      expect(awakeIndices(h).where((i) => i > 21), [
        ...range(204, 216),
        ...range(294, 299),
      ]);
      expect(h.wasoMinutes, 13 + 6);
      expect(h.awakenings, 1);
    });

    test('evre toplamı = TST = geçerli − dalma − WASO', () {
      expect(h.stages.total, 300 - 21 - 19);
      expect(h.totalSleepMinutes, h.stages.total);
      expect(
        h.stages.deep + h.stages.rem + h.stages.light,
        h.minutes.where((m) => m != null && m != SleepStage.awake).length,
      );
    });

    test('baştaki bilinmeyen dakikalar dalmaya girmez', () {
      final c = [...List.filled(30, MovementStageRules.unknown), ...zeros(200)];
      final h = est(c);
      expect(h.latencyMinutes, 0);
      expect(h.stages.total, 200);
      expect(h.validMinutes, 200);
    });
  });

  group('uç geceler', () {
    test('tamamen hareketsiz gece: tümü uyku, dalma/WASO 0', () {
      final h = est(zeros(480));
      expect(h.latencyMinutes, 0);
      expect(h.wasoMinutes, 0);
      expect(h.awakenings, 0);
      expect(h.stages.total, 480);
      expect(h.stages.rem, 0);
      // Derin yalnız 1–3. döngüde ve döngü tavanına kadar.
      expect(h.stages.deep, (0.45 * 90).floor() + (0.35 * 90).floor() + 13);
    });

    test('tamamen hareketli gece: tahmin yok (null) → kayıt eski tahmine '
        'düşer, "0 dk uyku" yazılmaz', () {
      expect(MovementStageEstimator.estimate(List.filled(480, 60)), isNull);
      expect(
        MovementStageEstimator.estimate([
          ...List.filled(200, 150),
          ...List.filled(100, MovementStageRules.unknown),
        ]),
        isNull,
      );
    });

    test('deterministik: aynı dizi aynı hipnogram', () {
      final c = withBlock(300, 100, 16, 13)..[250] = 49;
      expect(est(c), est(List.of(c)));
    });
  });

  group('gece yarısı', () {
    test('sayaç dakikası gece yarısını aşınca kesintisiz sürer', () {
      final counter = MovementCounter(DateTime(2026, 10, 20, 23, 59, 30));
      expect(counter.start, DateTime(2026, 10, 20, 23, 59));
      counter
        ..add(DateTime(2026, 10, 20, 23, 59, 40), 9.8)
        ..add(DateTime(2026, 10, 21, 0, 0, 0, 100), 9.8)
        ..add(DateTime(2026, 10, 21, 0, 0, 0, 200), 10.5);
      expect(counter.snapshot(DateTime(2026, 10, 21, 0, 1)), [0, 1]);
      expect(
        MovementRecorder.keyFor(DateTime(2026, 10, 21, 0, 30)),
        '2026-10-20',
      );
      expect(
        MovementRecorder.keyFor(DateTime(2026, 10, 20, 23, 30)),
        '2026-10-20',
      );
    });
  });

  test('applyMovement hiç günlük yokken TST = hipnogram TST', () {
    final c = withBlock(480, 0, 20, 13);
    final h = est(c);
    final entry = SleepEntry(
      id: '2026-10-20',
      bedtime: DateTime(2026, 10, 20, 23),
      wake: DateTime(2026, 10, 21, 7),
    );
    final applied = applyMovement(entry, h);
    expect(applied.diaryFromMovement, isTrue);
    expect(applied.hasUserDiary, isFalse);
    expect(applied.totalSleepMinutes, h.totalSleepMinutes);
    expect(stagesOf(applied).total, applied.totalSleepMinutes);
  });
}
