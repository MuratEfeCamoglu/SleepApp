import 'dart:async';

import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/track_sleep/data/movement_recorder.dart';

/// Sentetik 8 saatlik gece: 15 dk dalma kıpırtısı, 5 döngü (hafif → derin
/// → hafif → REM mikro hareketleri → 2 dk dönme), sabah 15 dk uyanıklık.
List<int> syntheticNight() {
  final c = <int>[];
  void add(int n, int Function(int i) v) {
    for (var i = 0; i < n; i++) {
      c.add(v(i));
    }
  }

  int light(int i) => i % 4 == 0 ? 3 : 0;
  add(15, (_) => 40);
  const deep = [35, 25, 10, 0, 0];
  const rem = [10, 15, 20, 25, 30];
  for (var k = 0; k < 5; k++) {
    add(20, light);
    add(deep[k], (_) => 0);
    add(90 - 20 - deep[k] - rem[k] - 2, light);
    add(rem[k], (i) => i.isEven ? 2 : 0);
    add(2, (_) => 60);
  }
  add(15, (_) => 50);
  return c;
}

class MutableClock extends Clock {
  MutableClock(this.value);

  DateTime value;

  @override
  DateTime now() => value;
}

class FakeSensor implements MovementSensor {
  final controller = StreamController<double>.broadcast();

  @override
  bool get isAvailable => true;

  @override
  Stream<double> magnitudes() => controller.stream;
}

class FakeWake implements ScreenWake {
  int enabled = 0;
  int disabled = 0;

  bool get on => enabled > disabled;

  @override
  Future<void> enable() async => enabled++;

  @override
  Future<void> disable() async => disabled++;
}
