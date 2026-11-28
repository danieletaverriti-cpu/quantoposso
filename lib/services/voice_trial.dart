import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Le prove gratuite della nota vocale per chi non e Pro.
///
/// Il conteggio sta in un file sul telefono. Una prova si consuma solo
/// quando la spesa vocale viene davvero salvata.
class VoiceTrial {
  VoiceTrial._();
  static final VoiceTrial instance = VoiceTrial._();

  static const int freeUses = 10;

  /// Prove ancora disponibili (aggiornato in tempo reale per i badge).
  final ValueNotifier<int> remaining = ValueNotifier<int>(freeUses);

  bool _loaded = false;
  int _used = 0;

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/voice_trial.txt');
  }

  Future<void> load() async {
    if (_loaded) return;
    try {
      final f = await _file();
      if (await f.exists()) {
        _used = int.tryParse((await f.readAsString()).trim()) ?? 0;
      }
    } catch (_) {}
    _loaded = true;
    remaining.value = (freeUses - _used).clamp(0, freeUses).toInt();
  }

  Future<void> consume() async {
    await load();
    _used++;
    remaining.value = (freeUses - _used).clamp(0, freeUses).toInt();
    try {
      final f = await _file();
      await f.writeAsString('$_used', flush: true);
    } catch (_) {}
  }
}
