import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:balaynimo/features/panorama/presentation/panorama_html.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_web_stub.dart'
    if (dart.library.js_interop) 'package:balaynimo/features/panorama/presentation/panorama_web.dart';

/// Pannellum 360 viewer in a WebView. Reloads when [config] changes.
class PanoramaView extends StatefulWidget {
  const PanoramaView({
    super.key,
    required this.config,
    this.editMode = false,
    this.onPick,
    this.onHotspot,
    this.onViewReported,
    this.onController,
  });

  /// Output of `PanoramaRules.viewerConfig`.
  final Map<String, dynamic> config;
  final bool editMode;

  /// Edit mode: the user tapped the panorama at (yaw, pitch).
  final void Function(double yaw, double pitch)? onPick;

  /// View mode: the user tapped an info/appliance hotspot.
  final void Function(String label, String description, String type)? onHotspot;

  /// Response to [PanoramaViewController.requestView].
  final void Function(double yaw, double pitch, double hfov)? onViewReported;
  final void Function(PanoramaViewController controller)? onController;

  @override
  State<PanoramaView> createState() => _PanoramaViewState();
}

/// Lets a parent ask the viewer for its current camera.
class PanoramaViewController {
  PanoramaViewController._(this._state);
  final _PanoramaViewState _state;
  Future<void> requestView() => _state._run('getView()');
}

class _PanoramaViewState extends State<PanoramaView> {
  late final WebViewController _web;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
        if (!kIsWeb) {
      _web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF111111))
        ..addJavaScriptChannel('Flutter', onMessageReceived: _onMessage)
        ..loadHtmlString(panoramaViewerHtml, baseUrl: 'https://balaynimo.app/');
    }
    widget.onController?.call(PanoramaViewController._(this));
  }

  Future<void> _run(String js) => _web.runJavaScript(js);

  void _onMessage(JavaScriptMessage m) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(m.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (data['type']) {
      case 'ready':
        _ready = true;
        _push();
      case 'pick':
        widget.onPick?.call(
            (data['yaw'] as num).toDouble(), (data['pitch'] as num).toDouble());
      case 'hotspot':
        widget.onHotspot?.call(
            (data['label'] as String?) ?? '',
            (data['description'] as String?) ?? '',
            (data['hsType'] as String?) ?? 'info');
      case 'view':
        widget.onViewReported?.call(
            (data['yaw'] as num).toDouble(),
            (data['pitch'] as num).toDouble(),
            (data['hfov'] as num).toDouble());
      case 'error':
        if (mounted) {
          setState(() => _error =
              'The 360 image could not be loaded. Check your connection and the image.');
        }
    }
  }

  Future<void> _push() async {
    if (!_ready) return;
    if (mounted) setState(() => _error = null);
    final scenes = (widget.config['scenes'] as Map?) ?? const {};
    if (scenes.isEmpty) return;
    await _run('initViewer(${jsonEncode(widget.config)})');
    await _run('setEditMode(${widget.editMode})');
  }

  @override
  void didUpdateWidget(covariant PanoramaView old) {
    super.didUpdateWidget(old);
    if (jsonEncode(old.config) != jsonEncode(widget.config)) {
      _push();
    } else if (old.editMode != widget.editMode) {
      _run('setEditMode(${widget.editMode})');
    }
  }

  @override
  Widget build(BuildContext context) {
        if (kIsWeb) {
      final config = jsonEncode(widget.config).replaceAll('<', r'\u003c');
      return panoramaWeb(
        panoramaViewerHtml.replaceFirst("post({type: 'ready'});",
            'initViewer($config);'),
        ValueKey(config),
      );
    }
    return Stack(children: [
      WebViewWidget(controller: _web),
      if (_error != null)
        Center(
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: Colors.black87, borderRadius: BorderRadius.circular(12)),
            child: Text(_error!, style: const TextStyle(color: Colors.white)),
          ),
        ),
    ]);
  }
}
