import 'dart:async';

import 'package:shorebird_code_push/shorebird_code_push.dart';

/// Starts a background code-push check (non-blocking: never gates
/// startup, per the Shorebird docs). For Shorebird-built releases the
/// native updater also auto-downloads in the background; this call
/// additionally nudges an outdated install to download its patch now
/// (applied on next launch). No-ops in debug/profile and in builds
/// that were not produced by `shorebird build` (isAvailable == false),
/// and never throws into app startup.
void initCodePush() {
  try {
    final ShorebirdUpdater updater = ShorebirdUpdater();
    if (!updater.isAvailable) return;
    unawaited(
      updater
          .checkForUpdate()
          .then((UpdateStatus status) {
            if (status == UpdateStatus.outdated) {
              return updater.update();
            }
            return null;
          })
          .catchError((Object _) => null),
    );
  } catch (_) {
    // Code push must never break app startup.
  }
}
