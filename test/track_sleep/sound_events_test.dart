import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:uyku/features/track_sleep/domain/sound_events.dart';

/// [n] dakikalık sessiz gece: ortalama -60, tepe -58 dBFS.
List<int?> _quiet(int n, {int level = -58}) => List<int?>.filled(n, level);

void main() {
  group('soundFloor', () {
    test('ortalamaların medyanı; bilinmeyen dakikalar sayılmaz', () {
      expect(soundFloor([-60, null, -50, -70, null]), -60);
      expect(soundFloor([-60, -58, -40, -62, -61]), -60);
    });

    test('hiç ölçüm yoksa null', () {
      expect(soundFloor([null, null]), isNull);
      expect(soundFloor(const []), isNull);
    });
  });

  group('detectSoundEvents', () {
    test('sessiz gece: olay yok', () {
      final means = List<int?>.filled(480, -60);
      final peaks = [for (var i = 0; i < 480; i++) -60 + (i % 5)];
      expect(detectSoundEvents(peaks, means), isEmpty);
    });

    test('tek yüksek tepe (taban +30): loud', () {
      final means = List<int?>.filled(120, -60);
      final peaks = _quiet(120)..[50] = -30;
      expect(detectSoundEvents(peaks, means), [
        const SoundEvent(
          start: 50,
          minutes: 1,
          peak: -30,
          kind: SoundEventKind.loud,
        ),
      ]);
    });

    test('15 dk düzenli orta seviye (taban +18 ±1): possibleSnoring', () {
      final means = List<int?>.filled(120, -60);
      final peaks = _quiet(120);
      for (var i = 40; i < 55; i++) {
        peaks[i] = i.isEven ? -42 : -43;
      }
      final events = detectSoundEvents(peaks, means);
      expect(events, hasLength(1));
      expect(events.single.kind, SoundEventKind.possibleSnoring);
      expect(events.single.start, 40);
      expect(events.single.minutes, 15);
      expect(SoundSummary.of(events).snoringMinutes, 15);
      expect(SoundSummary.of(events).eventCount, 0);
    });

    test('kısa boşluklu düzenli bölüm de tek horlama bölümüdür', () {
      final means = List<int?>.filled(120, -60);
      final peaks = _quiet(120);
      // 12 dk: 10 aday, araya serpiştirilmiş 2 sessiz dakika (%83).
      for (var i = 30; i < 42; i++) {
        peaks[i] = (i == 33 || i == 38) ? -58 : -48;
      }
      final events = detectSoundEvents(peaks, means);
      expect(events.single.kind, SoundEventKind.possibleSnoring);
      expect(events.single.minutes, 12);
    });

    test('düzensiz seviyeler (std ≥ 4 dB): horlama değil, other', () {
      final means = List<int?>.filled(120, -60);
      final peaks = _quiet(120);
      const pattern = [-44, -37, -52, -36, -45, -38];
      for (var i = 40; i < 55; i++) {
        peaks[i] = pattern[i % pattern.length];
      }
      final events = detectSoundEvents(peaks, means);
      expect(
        events.where((e) => e.kind == SoundEventKind.possibleSnoring),
        isEmpty,
      );
      expect(events, isNotEmpty);
      expect(events.every((e) => e.kind == SoundEventKind.other), isTrue);
    });

    test('kısa düzenli bölüm (< 10 dk): horlama değil', () {
      final means = List<int?>.filled(60, -60);
      final peaks = _quiet(60);
      for (var i = 20; i < 28; i++) {
        peaks[i] = -42;
      }
      final events = detectSoundEvents(peaks, means);
      expect(events.single.kind, SoundEventKind.other);
      expect(events.single.minutes, 8);
    });

    test('uzun çok yüksek ses (> 5 dk) loud değil other', () {
      final means = List<int?>.filled(60, -60);
      final peaks = _quiet(60);
      for (var i = 10; i < 17; i++) {
        peaks[i] = -30;
      }
      expect(detectSoundEvents(peaks, means).single.kind, SoundEventKind.other);
    });

    test('ardışık olay dakikaları birleşir, ayrıklar ayrı sayılır', () {
      final means = List<int?>.filled(60, -60);
      final peaks = _quiet(60)
        ..[10] = -40
        ..[11] = -38
        ..[30] = -40;
      final events = detectSoundEvents(peaks, means);
      expect(events.map((e) => (e.start, e.minutes, e.peak)), [
        (10, 2, -38),
        (30, 1, -40),
      ]);
    });

    test('bilinmeyen (null) dakikalar olay sayılmaz ve olayı böler', () {
      final means = List<int?>.filled(60, -60)
        ..[20] = null
        ..[21] = null;
      final peaks = _quiet(60)
        ..[19] = -40
        ..[20] = null
        ..[21] = null
        ..[22] = -40;
      final events = detectSoundEvents(peaks, means);
      expect(events.map((e) => e.start), [19, 22]);
      expect(events.every((e) => e.minutes == 1), isTrue);
    });

    test('hiç ölçüm yoksa (hepsi null) olay yok', () {
      expect(
        detectSoundEvents(List<int?>.filled(30, null), List.filled(30, null)),
        isEmpty,
      );
    });

    test('taban yüksekse (fan) eşik ona göre kayar', () {
      // Sürekli -35 dBFS uğultu: -22 tepe olay değil (taban +13).
      final means = List<int?>.filled(60, -35);
      final peaks = List<int?>.filled(60, -33)..[25] = -22;
      expect(detectSoundEvents(peaks, means), isEmpty);
      peaks[25] = -18; // taban +17
      expect(detectSoundEvents(peaks, means).single.kind, SoundEventKind.other);
    });

    test('horlama bölümündeki çok yüksek dakika ayrı loud olaydır', () {
      final means = List<int?>.filled(120, -60);
      final peaks = _quiet(120);
      for (var i = 40; i < 56; i++) {
        peaks[i] = -44;
      }
      peaks[48] = -30;
      final events = detectSoundEvents(peaks, means);
      expect(
        events.map((e) => e.kind),
        containsAll([SoundEventKind.possibleSnoring, SoundEventKind.loud]),
      );
      final summary = SoundSummary.of(events);
      expect(summary.eventCount, 1);
      expect(summary.snoringMinutes, 16);
    });

    test('deterministik', () {
      final means = List<int?>.filled(200, -60);
      final peaks = [for (var i = 0; i < 200; i++) -60 + (i * 7) % 30];
      expect(
        detectSoundEvents(peaks, means),
        detectSoundEvents([...peaks], [...means]),
      );
    });
  });

  group('pcm16Dbfs', () {
    Uint8List pcm(List<int> samples) {
      final data = ByteData(samples.length * 2);
      for (var i = 0; i < samples.length; i++) {
        data.setInt16(i * 2, samples[i], Endian.little);
      }
      return data.buffer.asUint8List();
    }

    test('sessizlik ve boş parça alt sınırdır', () {
      expect(pcm16Dbfs(pcm([0, 0, 0])), SoundEventRules.minDb);
      expect(pcm16Dbfs(Uint8List(0)), SoundEventRules.minDb);
    });

    test('tam ölçek kare dalga ≈ 0 dBFS, yarısı ≈ -6 dBFS', () {
      expect(pcm16Dbfs(pcm([32767, -32768, 32767, -32768])), closeTo(0, 0.01));
      expect(pcm16Dbfs(pcm([16384, -16384])), closeTo(-6.02, 0.01));
    });
  });

  group('SoundLevelCounter', () {
    final start = DateTime(2026, 10, 20, 23, 0, 30);

    test('dakika başına ortalama ve tepe; boş dakikalar null', () {
      final c = SoundLevelCounter(start)
        ..add(DateTime(2026, 10, 20, 23, 0, 10), -60)
        ..add(DateTime(2026, 10, 20, 23, 0, 40), -50)
        ..add(DateTime(2026, 10, 20, 23, 2, 5), -41.6);
      final (means, peaks) = c.snapshot(DateTime(2026, 10, 20, 23, 4));
      expect(means, [-55, null, -42, null]);
      expect(peaks, [-50, null, -42, null]);
    });

    test('kayıtlı veriye devam eder; aralık dışı değerler kırpılır', () {
      final c = SoundLevelCounter(
        start,
        means: const [-60, null],
        peaks: const [-58, null],
      )..add(DateTime(2026, 10, 20, 23, 2), 3);
      final (means, peaks) = c.snapshot(DateTime(2026, 10, 20, 23, 3));
      expect(means, [-60, null, 0]);
      expect(peaks, [-58, null, 0]);
      expect(clampDb(-500), SoundEventRules.minDb);
      expect(clampDb(double.nan), SoundEventRules.minDb);
    });
  });
}
