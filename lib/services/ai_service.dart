import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import '../data/models.dart';
import 'category_guesser.dart';

/// Chiede categoria e peso sul budget a Claude, passando dal nostro server
/// su Cloudflare (la chiave Anthropic non e mai dentro l'app).
///
/// Va usato solo quando le regole locali non trovano nulla. Se manca la
/// rete, il server e occupato o il limite giornaliero e finito, restituisce
/// null e l'app continua a funzionare come prima.
class AiService {
  AiService._();
  static final AiService instance = AiService._();

  static const String _endpoint =
      'https://quantoposso-ai.daniele-taverriti.workers.dev/categorize';

  // Codice condiviso con il server: tiene lontani i curiosi, non e un segreto
  // forte. La protezione vera sono i limiti sul server e su Anthropic.
  static const String _appKey = '8b5af2bfa4a63db4133d4d2a03d5447e';

  static const Duration _timeout = Duration(seconds: 6);

  String? _installId;
  bool? _consent; // null = non ancora deciso
  bool _consentLoaded = false;
  final Map<String, CategoryGuess> _cache = {};

  /// Identificativo casuale e anonimo di questa installazione: serve solo
  /// al server per il limite giornaliero. Non e collegato a nessun dato.
  Future<String> _getInstallId() async {
    final cached = _installId;
    if (cached != null) return cached;

    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/ai_install_id.txt');

    if (await file.exists()) {
      final saved = (await file.readAsString()).trim();
      if (RegExp(r'^[A-Za-z0-9-]{16,64}$').hasMatch(saved)) {
        return _installId = saved;
      }
    }

    final rnd = Random.secure();
    final id = List.generate(
      32,
      (_) => rnd.nextInt(16).toRadixString(16),
    ).join();

    await file.writeAsString(id, flush: true);
    return _installId = id;
  }

  Future<File> _consentFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/ai_consent.txt');
  }

  /// null = l'utente non ha ancora scelto, true = consenso dato, false = negato.
  Future<bool?> consentDecision() async {
    if (_consentLoaded) return _consent;

    try {
      final file = await _consentFile();
      if (await file.exists()) {
        final v = (await file.readAsString()).trim();
        if (v == 'yes') _consent = true;
        if (v == 'no') _consent = false;
      }
    } catch (_) {}

    _consentLoaded = true;
    return _consent;
  }

  Future<void> setConsent(bool value) async {
    _consent = value;
    _consentLoaded = true;
    try {
      final file = await _consentFile();
      await file.writeAsString(value ? 'yes' : 'no', flush: true);
    } catch (_) {}
  }

  ExpenseImpact? _impactFrom(Object? raw) {
    switch (raw) {
      case 'daily':
        return ExpenseImpact.daily;
      case 'weekly':
        return ExpenseImpact.weekly;
      case 'cycle':
        return ExpenseImpact.cycle;
    }
    return null;
  }

  Future<CategoryGuess?> categorize(String note, {double? amount}) async {
    // Senza consenso esplicito non esce nulla dal telefono.
    if (await consentDecision() != true) return null;

    final key = CategoryGuesser.normalize(note);
    if (key.length < 4) return null;

    final cached = _cache[key];
    if (cached != null) return cached;

    final client = HttpClient()..connectionTimeout = _timeout;

    try {
      final installId = await _getInstallId();

      final req = await client.postUrl(Uri.parse(_endpoint)).timeout(_timeout);
      req.headers.contentType = ContentType.json;
      req.headers.set('X-QP-Key', _appKey);
      req.headers.set('X-QP-Install', installId);
      req.add(utf8.encode(jsonEncode({
        'note': note.trim(),
        if (amount != null && amount > 0) 'amount': amount,
      })));

      final res = await req.close().timeout(_timeout);
      final body = await res.transform(utf8.decoder).join().timeout(_timeout);

      if (res.statusCode != 200) return null;

      final data = jsonDecode(body);
      if (data is! Map) return null;

      final category = data['category'];
      final impact = _impactFrom(data['impact']);
      if (category is! String || category.isEmpty || impact == null) {
        return null;
      }

      final guess = CategoryGuess(category: category, impact: impact);
      _cache[key] = guess;
      return guess;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
