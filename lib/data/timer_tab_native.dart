void Function() observeTimerTab({
  required void Function() onStorageChanged,
  required void Function() onAcquired,
  required Future<void> Function() flush,
  void Function()? onWaiting,
  void Function()? onIsolated,
}) =>
    () {};

void clearTimerPreset(List<String> keys) {}
