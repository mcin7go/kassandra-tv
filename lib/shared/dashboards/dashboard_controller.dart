import 'dart:async';

import '../i18n/i18n.dart';

import 'package:flutter/foundation.dart';

import 'models.dart';

/// Holds the latest home snapshot and refreshes it periodically.
class DashboardController extends ChangeNotifier {
  final DashboardSource source;
  final DateTime Function() clock;
  final Duration interval;
  DashboardController(this.source, {DateTime Function()? clock, this.interval = const Duration(seconds: 15)})
    : clock = clock ?? DateTime.now;

  HomeSnapshot? snapshot;
  String? error;
  Timer? _timer;
  bool _disposed = false;

  void start() {
    refresh();
    _timer = Timer.periodic(interval, (_) => refresh());
  }

  Future<void> refresh() async {
    try {
      snapshot = await source.home();
      error = null;
    } catch (_) {
      error = tr('Nie udało się pobrać danych domu.');
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
