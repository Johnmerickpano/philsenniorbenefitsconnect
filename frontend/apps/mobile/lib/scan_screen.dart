import 'dart:io' show Platform;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'card_reader.dart';

/// Reads the front of an Oroquieta OSCA ID card with the camera and returns
/// its Control No. and date of birth ([CardReading]); no QR code needed.
///
/// Text is recognised on the phone (Google ML Kit, offline): the card image
/// never leaves the device. A reading is accepted only when two frames in a
/// row agree, so one misread cannot open the wrong record.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

enum _Status { starting, looking, reading, denied, unavailable }

class _ScanScreenState extends State<ScanScreen> {
  CameraController? _camera;
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  _Status _status = _Status.starting;
  bool _processing = false;
  bool _done = false;
  bool _torch = false;
  DateTime _lastRun = DateTime.fromMillisecondsSinceEpoch(0);
  CardReading? _previous;

  static const _interval = Duration(milliseconds: 500);

  /// Diagnostic logging (frames, errors, recognised text): debug builds, or a test
  /// build made with --dart-define=SCAN_DEBUG=true. Never on in the normal app,
  /// because real cards hold personal data.
  static const _log = kDebugMode || bool.fromEnvironment('SCAN_DEBUG');

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      final back = cameras.where((c) => c.lensDirection == CameraLensDirection.back).firstOrNull ?? cameras.firstOrNull;
      if (back == null) {
        if (mounted) setState(() => _status = _Status.unavailable);
        return;
      }
      final camera = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
      await camera.initialize();
      if (!mounted) {
        await camera.dispose();
        return;
      }
      _camera = camera;
      setState(() => _status = _Status.looking);
      await camera.startImageStream(_onFrame);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() => _status = e.code.contains('Denied') ? _Status.denied : _Status.unavailable);
    }
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_processing || _done || DateTime.now().difference(_lastRun) < _interval) return;
    _processing = true;
    _lastRun = DateTime.now();
    try {
      final input = _toInputImage(image);
      if (_log) {
        debugPrint(
          '[card-scan] frame ${image.width}x${image.height} format=${image.format.group}/${image.format.raw} '
          'planes=${image.planes.length} usable=${input != null}',
        );
      }
      if (input == null) return;
      final text = await _recognizer.processImage(input);
      final lines = [
        for (final block in text.blocks)
          for (final line in block.lines) OcrLine(line.text, line.boundingBox),
      ];
      final reading = readOscaCard(lines);
      if (_log) {
        debugPrint('[card-scan] result=$reading lines=${lines.map((l) => l.text).join(' | ')}');
      }
      if (!mounted || _done) return;
      if (reading != null && reading == _previous) {
        _done = true;
        await _camera?.stopImageStream();
        if (mounted) Navigator.of(context).pop(reading);
        return;
      }
      _previous = reading;
      final seesCard = lines.any(
        (l) => l.text.toUpperCase().contains('OSCA') || l.text.toUpperCase().contains('CONTROL'),
      );
      final status = seesCard ? _Status.reading : _Status.looking;
      if (status != _status) setState(() => _status = status);
    } catch (e) {
      if (_log) debugPrint('[card-scan] error: $e');
      // A frame that cannot be read is skipped; the next one is tried.
    } finally {
      _processing = false;
    }
  }

  InputImage? _toInputImage(CameraImage image) {
    final camera = _camera;
    if (camera == null || image.planes.isEmpty) return null;
    // Combine how the camera sensor is mounted with how the phone is held, so the
    // card text reaches the recognizer upright even when the phone is turned sideways.
    const turns = {
      DeviceOrientation.portraitUp: 0,
      DeviceOrientation.landscapeLeft: 90,
      DeviceOrientation.portraitDown: 180,
      DeviceOrientation.landscapeRight: 270,
    };
    final sensor = camera.description.sensorOrientation;
    final held = turns[camera.value.deviceOrientation] ?? 0;
    final degrees = Platform.isAndroid
        ? (camera.description.lensDirection == CameraLensDirection.front
              ? (sensor + held) % 360
              : (sensor - held + 360) % 360)
        : sensor;
    final rotation = InputImageRotationValue.fromRawValue(degrees);
    final format = InputImageFormatValue.fromRawValue(image.format.raw as int);
    if (rotation == null || format == null) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _toggleTorch() async {
    final camera = _camera;
    if (camera == null) return;
    try {
      await camera.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      setState(() => _torch = !_torch);
    } on CameraException {
      // No flashlight on this phone.
    }
  }

  @override
  void dispose() {
    _done = true;
    final camera = _camera;
    _camera = null;
    camera?.dispose();
    _recognizer.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final camera = _camera;
    final message = switch (_status) {
      _Status.starting => 'Starting the camera…',
      _Status.looking => 'Point the camera at the front of your OSCA ID card.',
      _Status.reading => 'Hold the card steady inside the frame…',
      _Status.denied =>
        'Camera permission is off. Allow the camera in your phone settings, or type your OSCA ID instead.',
      _Status.unavailable => 'The camera is not available. Please type your OSCA ID instead.',
    };
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(context.tr('Scan your OSCA ID card'), style: t.titleLarge!.copyWith(color: Colors.white)),
        actions: [
          if (camera != null)
            IconButton(
              tooltip: context.tr('Flashlight'),
              icon: Icon(_torch ? Icons.flashlight_off_outlined : Icons.flashlight_on_outlined),
              onPressed: _toggleTorch,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (camera != null && camera.value.isInitialized)
                  ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        // previewSize is landscape; the screen is portrait.
                        width: camera.value.previewSize?.height ?? 1,
                        height: camera.value.previewSize?.width ?? 1,
                        child: CameraPreview(camera),
                      ),
                    ),
                  ),
                // Card-shaped guide (ID-1 card proportions, 85.6 × 54 mm).
                Center(
                  child: FractionallySizedBox(
                    widthFactor: 0.88,
                    child: AspectRatio(
                      aspectRatio: 85.6 / 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(PsbcRadii.md),
                          border: Border.all(
                            color: _status == _Status.reading ? PsbcColors.brandMint : Colors.white,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: Colors.black,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (_status == _Status.reading || _status == _Status.starting)
                        const Padding(
                          padding: EdgeInsets.only(right: 12),
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 3, color: PsbcColors.brandMint),
                          ),
                        ),
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(context.tr(message), style: t.titleMedium!.copyWith(color: Colors.white)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.transparent,
                        side: const BorderSide(color: Colors.white, width: 2),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.keyboard_rounded, size: 26),
                      label: Text(context.tr('Type it instead')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
