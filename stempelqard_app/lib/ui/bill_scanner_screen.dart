import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/receipt.dart';
import '../services/receipt_image_processor.dart';
import '../services/ocr_service.dart';
import '../services/receipt_parser_service.dart';
import '../theme/app_theme.dart';

class BillScannerScreen extends StatefulWidget {
  const BillScannerScreen({
    super.key,
    required this.ocrService,
    required this.receiptParserService,
  });

  final OcrService ocrService;
  final ReceiptParserService receiptParserService;

  @override
  State<BillScannerScreen> createState() => _BillScannerScreenState();
}

class _BillScannerScreenState extends State<BillScannerScreen> {
  CameraController? _controller;
  Future<void>? _cameraSetup;
  bool _processing = false;
  bool _flashOn = false;
  bool _flashBusy = false;
  Receipt? _receipt;
  String? _cameraError;
  String? _flashError;
  String? _ocrError;

  @override
  void initState() {
    super.initState();
    _cameraSetup = _setupCamera();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _setupCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _cameraError = 'Keine Kamera verfuegbar';
        return;
      }
      final camera = cameras.firstWhere(
        (item) => item.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.max,
        enableAudio: false,
      );
      await controller.initialize();
      try {
        await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } catch (_) {
        // Capture orientation lock is best-effort; the image processor also normalizes.
      }
      try {
        await controller.setFlashMode(FlashMode.off);
      } catch (_) {
        // Some devices expose the camera but not a controllable torch.
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _cameraError = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _cameraError = error.toString());
      } else {
        _cameraError = error.toString();
      }
    }
  }

  Future<void> _setFlash(bool enabled) async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _flashBusy ||
        _processing) {
      return;
    }

    setState(() {
      _flashBusy = true;
      _flashError = null;
    });

    try {
      await controller.setFlashMode(enabled ? FlashMode.torch : FlashMode.off);
      if (mounted) {
        setState(() {
          _flashOn = enabled;
          _flashError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _flashOn = false;
          _flashError = 'Blitz nicht verfuegbar';
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_flashError!)));
      }
    } finally {
      if (mounted) {
        setState(() => _flashBusy = false);
      }
    }
  }

  Future<void> _toggleFlash() async {
    if (_processing) {
      return;
    }
    await _setFlash(!_flashOn);
  }

  Future<void> _capture() async {
    if (_processing) {
      return;
    }

    setState(() => _processing = true);
    try {
      final controller = _controller;
      if (controller == null || !controller.value.isInitialized) {
        throw const OcrException('Kamera ist noch nicht bereit.');
      }

      final text = await _scanWithCamera(controller);
      if (_flashOn) {
        await _setFlash(false);
      }
      final receipt = await widget.receiptParserService.parseText(text);
      if (mounted) {
        setState(() {
          _receipt = receipt;
          _ocrError = null;
        });
      }
    } on OcrException catch (error) {
      if (mounted) {
        setState(() => _ocrError = error.message);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        const message = 'OCR konnte nicht gestartet werden.';
        setState(() => _ocrError = message);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) {
        setState(() => _processing = false);
      }
    }
  }

  Future<String> _scanWithCamera(CameraController controller) async {
    final previewSize = MediaQuery.sizeOf(context);
    final picture = await controller.takePicture();
    final ocrImagePath = await ReceiptImageProcessor.prepareForOcr(
      imagePath: picture.path,
      previewSize: previewSize,
      cropToGuide: true,
    );
    return widget.ocrService.recognizeBillImage(ocrImagePath);
  }

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    if (receipt != null) {
      return _ReviewView(
        receipt: receipt,
        onBack: () => setState(() => _receipt = null),
        onDone: () => Navigator.of(context).pop(receipt),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: _CameraBody(setup: _cameraSetup)),
          const Positioned.fill(child: _ScannerScrim()),
          const Positioned.fill(child: _ReceiptGuideOverlay()),
          Positioned(
            left: 10,
            right: 10,
            top: 0,
            child: SafeArea(
              bottom: false,
              minimum: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Schliessen',
                    icon: const Icon(Icons.close_rounded),
                  ),
                  const Spacer(),
                  Text(
                    'Rechnung',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  IconButton.filledTonal(
                    onPressed:
                        _controller?.value.isInitialized == true &&
                                !_flashBusy &&
                                !_processing
                            ? _toggleFlash
                            : null,
                    tooltip: _flashOn ? 'Blitz aus' : 'Blitz ein',
                    style: IconButton.styleFrom(
                      backgroundColor:
                          _flashOn
                              ? appCoral
                              : Colors.white.withValues(alpha: 0.88),
                      foregroundColor: _flashOn ? Colors.white : appInk,
                      disabledBackgroundColor: Colors.white.withValues(
                        alpha: 0.34,
                      ),
                      disabledForegroundColor: Colors.white70,
                    ),
                    icon: Icon(
                      _flashBusy
                          ? Icons.more_horiz_rounded
                          : _flashOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 20),
              child: _CaptureBar(
                busy: _processing,
                cameraError: _cameraError,
                flashError: _flashError,
                ocrError: _ocrError,
                onCapture: _capture,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraBody extends StatelessWidget {
  const _CameraBody({required this.setup});

  final Future<void>? setup;

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<_BillScannerScreenState>();
    return FutureBuilder<void>(
      future: setup,
      builder: (context, snapshot) {
        final controller = state?._controller;
        if (controller != null && controller.value.isInitialized) {
          return _FullscreenCameraPreview(controller: controller);
        }

        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }

        return const Center(
          child: Icon(
            Icons.receipt_long_rounded,
            color: Colors.white70,
            size: 82,
          ),
        );
      },
    );
  }
}

class _FullscreenCameraPreview extends StatelessWidget {
  const _FullscreenCameraPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;
        final screenHeight = constraints.maxHeight;
        final rawPreviewAspectRatio = controller.value.aspectRatio;
        final previewAspectRatio =
            screenHeight >= screenWidth
                ? 1 / rawPreviewAspectRatio
                : rawPreviewAspectRatio;

        var previewWidth = screenWidth;
        var previewHeight = previewWidth / previewAspectRatio;
        if (previewHeight < screenHeight) {
          previewHeight = screenHeight;
          previewWidth = previewHeight * previewAspectRatio;
        }

        return ClipRect(
          child: OverflowBox(
            maxWidth: previewWidth,
            maxHeight: previewHeight,
            child: SizedBox(
              width: previewWidth,
              height: previewHeight,
              child: CameraPreview(controller),
            ),
          ),
        );
      },
    );
  }
}

class _ScannerScrim extends StatelessWidget {
  const _ScannerScrim();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.50),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.42),
          ],
          stops: const [0, 0.23, 0.62, 1],
        ),
      ),
    );
  }
}

class _ReceiptGuideOverlay extends StatelessWidget {
  const _ReceiptGuideOverlay();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(child: CustomPaint(painter: _ReceiptGuidePainter()));
  }
}

class _ReceiptGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = receiptGuideRectFor(size);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(18));

    final borderPaint =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.34)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4;
    canvas.drawRRect(rrect, borderPaint);

    final cornerPaint =
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
    const corner = 42.0;
    const inset = 2.0;

    final left = rect.left + inset;
    final right = rect.right - inset;
    final topY = rect.top + inset;
    final bottom = rect.bottom - inset;

    canvas.drawLine(
      Offset(left, topY + corner),
      Offset(left, topY),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left, topY),
      Offset(left + corner, topY),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(right - corner, topY),
      Offset(right, topY),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(right, topY),
      Offset(right, topY + corner),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(left, bottom - corner),
      Offset(left, bottom),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left, bottom),
      Offset(left + corner, bottom),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(right - corner, bottom),
      Offset(right, bottom),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(right, bottom - corner),
      Offset(right, bottom),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CaptureBar extends StatelessWidget {
  const _CaptureBar({
    required this.busy,
    required this.cameraError,
    required this.flashError,
    required this.ocrError,
    required this.onCapture,
  });

  final bool busy;
  final String? cameraError;
  final String? flashError;
  final String? ocrError;
  final VoidCallback onCapture;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 108,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            cameraError == null
                ? Icons.document_scanner_rounded
                : Icons.receipt_long_rounded,
            color: appInk,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              cameraError ?? ocrError ?? flashError ?? 'OCR bereit',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: appInk,
              ),
            ),
          ),
          IconButton.filled(
            onPressed: busy ? null : onCapture,
            tooltip: 'Ausloesen',
            style: IconButton.styleFrom(
              backgroundColor: appCoral,
              foregroundColor: Colors.white,
              fixedSize: const Size.square(78),
            ),
            icon:
                busy
                    ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.8,
                        color: Colors.white,
                      ),
                    )
                    : const Icon(Icons.photo_camera_rounded, size: 34),
          ),
        ],
      ),
    );
  }
}

class _ReviewView extends StatelessWidget {
  const _ReviewView({
    required this.receipt,
    required this.onBack,
    required this.onDone,
  });

  final Receipt receipt;
  final VoidCallback onBack;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Artikel'),
        leading: IconButton(
          onPressed: onBack,
          tooltip: 'Zurueck',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: receipt.items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = receipt.items[index];
                  return ListTile(
                    tileColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    leading: const Icon(
                      Icons.local_activity_rounded,
                      color: appGold,
                    ),
                    title: Text(item.name),
                    subtitle: Text('${item.quantity} x'),
                    trailing: Text(item.totalPrice.toStringAsFixed(2)),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: OutlinedButton.icon(
                        onPressed: onBack,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: appInk,
                          side: BorderSide(
                            color: appInk.withValues(alpha: 0.28),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Neu scannen'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: FilledButton.icon(
                        onPressed: onDone,
                        style: FilledButton.styleFrom(
                          backgroundColor: appInk,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Speichern'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
