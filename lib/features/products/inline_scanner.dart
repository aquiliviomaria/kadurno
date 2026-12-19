import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app/components.dart';
import 'scan_gate.dart';

/// Camera stays inside the workflow and pauses while a scan is processed.
class InlineScanner extends StatefulWidget {
  const InlineScanner({
    super.key,
    required this.onCode,
    this.paused = false,
    this.cameraSupported,
  });
  final Future<String> Function(String) onCode;
  final bool paused;
  final bool? cameraSupported;
  @override
  State<InlineScanner> createState() => _InlineScannerState();
}

class _InlineScannerState extends State<InlineScanner>
    with WidgetsBindingObserver {
  final controller = MobileScannerController(
    autoStart: false,
    detectionSpeed: DetectionSpeed.normal,
  );
  final gate = ScanGate();
  bool enabled = false, foreground = true, changing = false, routeActive = true;
  String message = 'Enquadre o código de barras na câmara.';
  bool get supported =>
      widget.cameraSupported ??
      (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);
  @override
  void initState() {
    super.initState();
    enabled = supported;
    if (!supported) {
      message = 'Câmara não disponível nesta plataforma. Pesquise um produto.';
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeActive = TickerMode.valuesOf(context).enabled;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) syncCamera();
    });
  }

  @override
  void didUpdateWidget(InlineScanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) syncCamera();
  }

  bool get shouldRun =>
      enabled && foreground && routeActive && !widget.paused && !gate.busy;
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    syncCamera();
  }

  Future<void> syncCamera() async {
    if (!supported || changing) return;
    changing = true;
    final run = shouldRun;
    try {
      if (run) {
        await controller.start();
      } else if (controller.value.isRunning) {
        await controller.stop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          enabled = false;
          message = 'Câmara indisponível. Verifique a permissão nas definições do dispositivo.';
        });
      }
    } finally {
      changing = false;
      if (mounted && run != shouldRun) syncCamera();
    }
  }

  Future<void> accept(String code) async {
    if (widget.paused || !routeActive || !foreground) return;
    if (!gate.accept(code)) return;
    setState(() => message = 'A identificar produto…');
    await syncCamera();
    try {
      final feedback = await widget.onCode(code);
      if (mounted) {
        HapticFeedback.selectionClick();
        setState(() => message = feedback);
      }
    } catch (e) {
      if (mounted) setState(() => message = friendlyError(e));
    } finally {
      gate.complete();
      if (mounted) {
        setState(() {});
        await syncCamera();
      }
    }
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF163D36), Color(0xFF061E19)],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            if (supported && enabled)
              MobileScanner(
                controller: controller,
                onDetect: (capture) {
                  final codes = capture.barcodes
                      .map((b) => b.rawValue)
                      .whereType<String>()
                      .where((s) => s.isNotEmpty)
                      .toSet();
                  if (codes.length == 1) accept(codes.single);
                },
                errorBuilder: (_, _) => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Autorize a câmara nas definições ou use a pesquisa.',
                      style: TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            if (!enabled)
              const Center(
                child: Icon(
                  Icons.barcode_reader,
                  size: 64,
                  color: Color(0xFF98BAA6),
                ),
              ),
            IgnorePointer(
              child: Center(
                child: Container(
                  width: constraints.maxWidth * .72,
                  height: constraints.maxHeight * .4,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFF36DE91),
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 4,
              left: 8,
              right: 8,
              child: Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.black26,
                      ),
                      onPressed: gate.busy || !supported
                          ? null
                          : () async {
                              setState(() {
                                enabled = !enabled;
                                message = enabled
                                    ? 'Enquadre um código de barras.'
                                    : 'Scanner desligado. Pode pesquisar manualmente.';
                              });
                              await syncCamera();
                            },
                      icon: Icon(
                        enabled
                            ? Icons.stop_circle_outlined
                            : Icons.qr_code_scanner,
                      ),
                      label: Text(
                        enabled
                            ? 'Desligar scanner'
                            : supported
                            ? 'Ligar scanner'
                            : 'Câmara indisponível',
                      ),
                    ),
                  ),
                  if (supported && enabled) ...[
                    IconButton(
                      tooltip: 'Alternar câmara',
                      color: Colors.white,
                      onPressed: gate.busy
                          ? null
                          : () async {
                              try {
                                await controller.switchCamera();
                              } catch (_) {
                                if (mounted) {
                                  setState(
                                    () => message =
                                        'Não existe outra câmara disponível.',
                                  );
                                }
                              }
                            },
                      icon: const Icon(Icons.cameraswitch_outlined),
                    ),
                    IconButton(
                      tooltip: 'Lanterna',
                      color: Colors.white,
                      onPressed: () async {
                        try {
                          await controller.toggleTorch();
                        } catch (_) {
                          if (mounted) {
                            setState(() => message = 'Lanterna indisponível.');
                          }
                        }
                      },
                      icon: const Icon(Icons.flash_on),
                    ),
                  ],
                ],
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                color: Colors.black45,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (enabled)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size(44, 36),
                        ),
                        onPressed: gate.busy
                            ? null
                            : () => setState(() {
                                gate.rearm();
                                message = 'Pronto para o próximo exemplar.';
                              }),
                        child: const Text('Ler próximo exemplar'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
