import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../shared/shared.dart';
import 'setup_server.dart';
import 'setup_store.dart';

/// First start (or „Ustawienia”): connect the TV to Home Assistant from a phone.
/// The TV shows a QR code with its own address; the phone page sends the HA address and
/// token; the TV checks them against HA and saves them.
class SetupScreen extends StatefulWidget {
  final SetupStore store;
  final void Function(SavedSetup setup) onConfigured;
  final VoidCallback? onDemo;
  final VoidCallback? onCancel;

  /// Current setup when reconfiguring (prefills the phone page).
  final SavedSetup? current;

  /// Shown as an error until the phone sends a setup, e.g. what is wrong with `kassandra.ini`.
  final String? notice;

  /// Overridable for tests.
  final Future<String?> Function()? address;
  final Future<String?> Function(HaConfig config)? check;
  final SetupServer Function(Future<String?> Function(SetupForm) onSubmit, String initialUrl)? serverFactory;

  const SetupScreen({
    super.key,
    required this.store,
    required this.onConfigured,
    this.onDemo,
    this.onCancel,
    this.current,
    this.notice,
    this.address,
    this.check,
    this.serverFactory,
  });

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  SetupServer? _server;
  String? _link;
  String _status = tr('Uruchamianie…');
  bool _checking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.notice;
    _start();
  }

  Future<void> _start() async {
    final initial = widget.current?.url ?? 'http://homeassistant.local:8123';
    final server = (widget.serverFactory ?? (submit, url) => SetupServer(onSubmit: submit, initialUrl: url))(
      _submit,
      initial,
    );
    _server = server;
    try {
      final port = await server.start();
      final ip = await (widget.address ?? lanAddress)();
      if (!mounted) return;
      setState(() {
        if (ip == null) {
          _error = tr('Telewizor nie ma adresu w sieci domowej. Sprawdź Wi-Fi / kabel.');
          _status = '';
        } else {
          _link = 'http://$ip:$port/${server.code}';
          _status = tr('Czekam na telefon…');
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = tr('Nie udało się uruchomić konfiguracji ({e}).', {'e': e});
        _status = '';
      });
    }
  }

  Future<String?> _submit(SetupForm form) async {
    if (!mounted) return tr('Telewizor zamknął konfigurację.');
    setState(() {
      _checking = true;
      _error = null;
      _status = tr('Sprawdzam połączenie z Home Assistant…');
    });
    final setup = SavedSetup(form.url, form.token, homeJson: form.homeJson);
    String? error;
    if (form.homeJson != null && form.homeJson!.trim().isNotEmpty) {
      try {
        if (jsonDecode(form.homeJson!) is! Map) error = tr('Plik domu: oczekiwany obiekt JSON { … }.');
      } catch (_) {
        error = tr('Plik domu: niepoprawny JSON.');
      }
    }
    error ??= await (widget.check ?? checkHomeAssistant)(setup.config);
    if (!mounted) return error;
    if (error != null) {
      setState(() {
        _checking = false;
        _error = error;
        _status = tr('Popraw dane na telefonie.');
      });
      return error;
    }
    await widget.store.save(setup);
    setState(() {
      _checking = false;
      _status = tr('Połączono. Uruchamiam Kassandrę…');
    });
    // Let the phone receive its „done” page before the server stops.
    Timer(const Duration(milliseconds: 600), () => widget.onConfigured(setup));
    return null;
  }

  @override
  void dispose() {
    _server?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final t = context.text;
    Widget step(String n, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: k.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Text(n, style: t.titleMedium?.copyWith(color: k.accent)),
          ),
          const SizedBox(width: 18),
          Expanded(child: Text(text, style: t.titleMedium)),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: Colors.black,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(KTv.safeX, KTv.safeY, KTv.safeX, KTv.safeY),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      TvDot(k.accent),
                      const SizedBox(width: 12),
                      Text('Kassandra', style: t.headlineSmall),
                    ],
                  ),
                  const SizedBox(height: 48),
                  Text(tr('Połącz telewizor z Home Assistant'), style: t.displaySmall),
                  const SizedBox(height: 36),
                  step('1', tr('Zeskanuj kod telefonem (ta sama sieć Wi-Fi co telewizor).')),
                  step(
                    '2',
                    tr(
                      'Wpisz adres Home Assistant i wklej token długoterminowy\n(HA → twój profil → Bezpieczeństwo → Tokeny długoterminowe).',
                    ),
                  ),
                  step('3', tr('Kassandra sama znajdzie pokoje, termostaty, sceny, kamery i pogodę.')),
                  const Spacer(),
                  Text(
                    _error ?? _status,
                    style: t.titleMedium?.copyWith(color: _error != null ? k.danger : k.secondaryLabel),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      if (widget.onDemo != null)
                        SizedBox(
                          width: 520,
                          child: TvChip(
                            icon: Icons.play_circle_outline,
                            label: tr('Tryb demo (bez Home Assistant)'),
                            height: 64,
                            autofocus: true,
                            onPressed: widget.onDemo!,
                          ),
                        ),
                      if (widget.onCancel != null) ...[
                        const SizedBox(width: 16),
                        SizedBox(
                          width: 240,
                          child: TvChip(
                            icon: Icons.arrow_back,
                            label: tr('Wróć'),
                            height: 64,
                            autofocus: widget.onDemo == null,
                            onPressed: widget.onCancel!,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 80),
            SizedBox(
              width: 560,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 60),
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(KTv.radius)),
                    child: SizedBox(
                      width: 420,
                      height: 420,
                      child: _link == null
                          ? Center(
                              child: _error == null
                                  ? const CircularProgressIndicator()
                                  : const Icon(Icons.wifi_off, size: 96, color: Colors.black54),
                            )
                          : QrImageView(data: _link!, padding: EdgeInsets.zero, backgroundColor: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (_link != null) ...[
                    Text(
                      tr('albo wpisz w przeglądarce telefonu:'),
                      style: t.titleSmall?.copyWith(color: k.secondaryLabel),
                    ),
                    const SizedBox(height: 8),
                    Text(_link!, style: t.titleLarge, textAlign: TextAlign.center),
                  ],
                  if (_checking) ...[const SizedBox(height: 24), const CircularProgressIndicator()],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
