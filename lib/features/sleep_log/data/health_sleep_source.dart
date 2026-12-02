import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:uyku/features/sleep_log/domain/health_sleep_import.dart';

/// Cihazdaki sağlık uygulaması.
enum HealthPlatform {
  /// Desteklenmiyor (web, masaüstü, test): özellik gizlenir.
  none,

  /// Android: Health Connect.
  healthConnect,

  /// iOS: Apple Sağlık (HealthKit).
  appleHealth,
}

/// Sağlık uygulamasının kullanılabilirliği.
enum HealthAvailability {
  available,

  /// Health Connect yüklü değil.
  notInstalled,

  /// Health Connect güncellenmeli.
  updateRequired,

  /// Platform desteklemiyor.
  unsupported,
}

/// Sağlık uygulamasından uyku segmentleri okuyan kaynak (yalnız okuma).
abstract interface class HealthSleepSource {
  HealthPlatform get platform;

  Future<HealthAvailability> availability();

  /// Uyku verisini okuma izni ister; verilmezse false. (iOS okuma reddini
  /// bildirmez: true dönüp boş veri gelebilir.)
  Future<bool> requestPermission();

  /// `[from, to]` aralığındaki uyku segmentleri.
  Future<List<HealthSleepSegment>> fetch(DateTime from, DateTime to);

  /// Android: Health Connect'in mağaza sayfasını açar.
  Future<void> install();
}

/// Web/test: hiçbir şey yapmaz, satır görünmez.
class NoopHealthSleepSource implements HealthSleepSource {
  const NoopHealthSleepSource();

  @override
  HealthPlatform get platform => HealthPlatform.none;

  @override
  Future<HealthAvailability> availability() async =>
      HealthAvailability.unsupported;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<List<HealthSleepSegment>> fetch(DateTime from, DateTime to) async =>
      const [];

  @override
  Future<void> install() async {}
}

/// `health` paketiyle Health Connect (Android) / HealthKit (iOS).
class PluginHealthSleepSource implements HealthSleepSource {
  PluginHealthSleepSource();

  final Health _health = Health();
  bool _configured = false;

  static const _kinds = <HealthDataType, HealthSleepKind>{
    HealthDataType.SLEEP_SESSION: HealthSleepKind.inBed,
    HealthDataType.SLEEP_IN_BED: HealthSleepKind.inBed,
    HealthDataType.SLEEP_UNKNOWN: HealthSleepKind.inBed,
    HealthDataType.SLEEP_ASLEEP: HealthSleepKind.asleep,
    HealthDataType.SLEEP_AWAKE: HealthSleepKind.awake,
    HealthDataType.SLEEP_AWAKE_IN_BED: HealthSleepKind.awake,
    HealthDataType.SLEEP_OUT_OF_BED: HealthSleepKind.outOfBed,
    HealthDataType.SLEEP_LIGHT: HealthSleepKind.light,
    HealthDataType.SLEEP_DEEP: HealthSleepKind.deep,
    HealthDataType.SLEEP_REM: HealthSleepKind.rem,
  };

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  List<HealthDataType> get _types =>
      _kinds.keys.where(_health.isDataTypeAvailable).toList();

  @override
  HealthPlatform get platform => kIsWeb
      ? HealthPlatform.none
      : Platform.isAndroid
      ? HealthPlatform.healthConnect
      : Platform.isIOS
      ? HealthPlatform.appleHealth
      : HealthPlatform.none;

  @override
  Future<HealthAvailability> availability() async {
    switch (platform) {
      case HealthPlatform.none:
        return HealthAvailability.unsupported;
      case HealthPlatform.appleHealth:
        return HealthAvailability.available;
      case HealthPlatform.healthConnect:
        try {
          await _configure();
          return switch (await _health.getHealthConnectSdkStatus()) {
            HealthConnectSdkStatus.sdkAvailable => HealthAvailability.available,
            HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired =>
              HealthAvailability.updateRequired,
            _ => HealthAvailability.notInstalled,
          };
        } on Object {
          return HealthAvailability.notInstalled;
        }
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      await _configure();
      final types = _types;
      return await _health.requestAuthorization(
        types,
        permissions: [for (final _ in types) HealthDataAccess.READ],
      );
    } on Object {
      return false;
    }
  }

  @override
  Future<List<HealthSleepSegment>> fetch(DateTime from, DateTime to) async {
    await _configure();
    final points = await _health.getHealthDataFromTypes(
      types: _types,
      startTime: from,
      endTime: to,
    );
    return [
      for (final p in points)
        if (_kinds[p.type] case final kind?)
          HealthSleepSegment(
            start: p.dateFrom.toLocal(),
            end: p.dateTo.toLocal(),
            kind: kind,
          ),
    ];
  }

  @override
  Future<void> install() async {
    if (platform == HealthPlatform.healthConnect) {
      await _health.installHealthConnect();
    }
  }
}
