import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:kadurno/features/products/inline_scanner.dart';

class CameraPlatform extends MobileScannerPlatform {
  final captures = StreamController<BarcodeCapture?>.broadcast();
  int starts = 0, stops = 0;
  bool denied = false;
  @override
  Stream<BarcodeCapture?> get barcodesStream => captures.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Widget buildCameraView() =>
      const ColoredBox(key: Key('camera-preview'), color: Colors.grey);
  @override
  Future<MobileScannerViewAttributes> start(StartOptions options) async {
    starts++;
    if (denied) {
      throw const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
    }
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(640, 480),
      numberOfCameras: 1,
    );
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> updateScanWindow(Rect? window) async {}
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets(
    'camera starts automatically, detects barcodes, pauses and resumes',
    (tester) async {
      final original = MobileScannerPlatform.instance;
      final camera = CameraPlatform();
      MobileScannerPlatform.instance = camera;
      addTearDown(() async {
        MobileScannerPlatform.instance = original;
        await camera.captures.close();
      });
      final codes = <String>[];
      Widget app({bool paused = false}) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 240,
            child: InlineScanner(
              cameraSupported: true,
              paused: paused,
              onCode: (code) async {
                codes.add(code);
                return 'Produto adicionado';
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(camera.starts, 1);
      expect(find.byKey(const Key('camera-preview')), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      camera.captures.add(
        BarcodeCapture(barcodes: [const Barcode(rawValue: '1234567890123')]),
      );
      await tester.pumpAndSettle();
      expect(codes, ['1234567890123']);
      camera.captures.add(
        BarcodeCapture(barcodes: [const Barcode(rawValue: '1234567890123')]),
      );
      await tester.pumpAndSettle();
      expect(codes.length, 1);
      await tester.pumpWidget(app(paused: true));
      await tester.pumpAndSettle();
      final startsBefore = camera.starts;
      expect(camera.stops, greaterThan(0));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(camera.starts, greaterThan(startsBefore));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      final stopped = camera.stops;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(camera.stops, stopped);
      expect(camera.starts, greaterThan(startsBefore + 1));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('denied camera permission has an actionable message', (
    tester,
  ) async {
    final original = MobileScannerPlatform.instance;
    final camera = CameraPlatform()..denied = true;
    MobileScannerPlatform.instance = camera;
    addTearDown(() async {
      MobileScannerPlatform.instance = original;
      await camera.captures.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 240,
            child: InlineScanner(
              cameraSupported: true,
              onCode: (_) async => '',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(camera.starts, 1);
    expect(find.textContaining('Autorize a câmara'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
