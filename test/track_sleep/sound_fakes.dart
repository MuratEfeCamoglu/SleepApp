import 'dart:async';

import 'package:uyku/features/track_sleep/data/sound_level_recorder.dart';

/// Sahte mikrofon: yalnız seviye sayıları (dBFS) yayar; ses verisi yoktur.
class FakeSoundSource implements SoundLevelSource {
  FakeSoundSource({this.permission = true, this.cancelError = false});

  late final StreamController<double> controller =
      StreamController<double>.broadcast(onCancel: () => cancels++);
  bool permission;

  /// true ise aboneliğin iptali hata verir; kaydedici yine kapanmalı.
  final bool cancelError;
  int cancels = 0;
  int permissionRequests = 0;
  int listens = 0;

  bool get listening => controller.hasListener;

  @override
  bool get isAvailable => true;

  @override
  Future<bool> hasPermission({bool request = false}) async {
    if (request) permissionRequests++;
    return permission;
  }

  @override
  Stream<double> levels() {
    listens++;
    return cancelError
        ? _FailingCancelStream(controller.stream)
        : controller.stream;
  }
}

class _FailingCancelStream extends Stream<double> {
  _FailingCancelStream(this._inner);

  final Stream<double> _inner;

  @override
  StreamSubscription<double> listen(
    void Function(double event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _FailingCancelSubscription(
    _inner.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    ),
  );
}

class _FailingCancelSubscription implements StreamSubscription<double> {
  _FailingCancelSubscription(this._inner);

  final StreamSubscription<double> _inner;

  @override
  Future<void> cancel() async {
    await _inner.cancel();
    throw StateError('iptal hatası');
  }

  @override
  void onData(void Function(double data)? handleData) =>
      _inner.onData(handleData);

  @override
  void onError(Function? handleError) => _inner.onError(handleError);

  @override
  void onDone(void Function()? handleDone) => _inner.onDone(handleDone);

  @override
  void pause([Future<void>? resumeSignal]) => _inner.pause(resumeSignal);

  @override
  void resume() => _inner.resume();

  @override
  bool get isPaused => _inner.isPaused;

  @override
  Future<E> asFuture<E>([E? futureValue]) => _inner.asFuture(futureValue);
}
