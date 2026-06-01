import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/receipt.dart';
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
  Receipt? _receipt;
  String? _cameraError;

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
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      _controller = controller;
    } catch (error) {
      _cameraError = error.toString();
    }
  }

  Future<void> _capture() async {
    if (_processing) {
      return;
    }

    setState(() => _processing = true);
    try {
      final controller = _controller;
      final text =
          controller != null && controller.value.isInitialized
              ? await _scanWithCamera(controller)
              : ReceiptParserService.sampleReceiptText;
      final receipt = await widget.receiptParserService.parseText(text);
      if (mounted) {
        setState(() => _receipt = receipt);
      }
    } finally {
      if (mounted) {
        setState(() => _processing = false);
      }
    }
  }

  Future<String> _scanWithCamera(CameraController controller) async {
    final picture = await controller.takePicture();
    return widget.ocrService.recognizeBillImage(picture.path);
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
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(child: _CameraBody(setup: _cameraSetup)),
            Positioned(
              left: 10,
              right: 10,
              top: 8,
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
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 20,
              child: _CaptureBar(
                busy: _processing,
                cameraError: _cameraError,
                onCapture: _capture,
              ),
            ),
          ],
        ),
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
          return Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: CameraPreview(controller),
            ),
          );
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

class _CaptureBar extends StatelessWidget {
  const _CaptureBar({
    required this.busy,
    required this.cameraError,
    required this.onCapture,
  });

  final bool busy;
  final String? cameraError;
  final VoidCallback onCapture;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 86,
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
              cameraError == null ? 'OCR bereit' : 'Demo-Rechnung',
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
              fixedSize: const Size.square(58),
            ),
            icon:
                busy
                    ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                    : const Icon(Icons.photo_camera_rounded),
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
              child: SizedBox(
                width: double.infinity,
                height: 52,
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
    );
  }
}
