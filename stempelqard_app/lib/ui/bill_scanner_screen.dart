import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/merchant.dart';
import '../models/receipt.dart';
import '../services/receipt_image_processor.dart';
import '../services/ocr_service.dart';
import '../services/receipt_parser_service.dart';
import '../services/receipt_qr_service.dart';
import '../theme/app_theme.dart';

class BillScannerScreen extends StatefulWidget {
  const BillScannerScreen({
    super.key,
    required this.ocrService,
    required this.receiptParserService,
    required this.merchants,
  });

  final OcrService ocrService;
  final ReceiptParserService receiptParserService;
  final List<Merchant> merchants;

  @override
  State<BillScannerScreen> createState() => _BillScannerScreenState();
}

class _BillScannerScreenState extends State<BillScannerScreen> {
  final ReceiptQrService _receiptQrService = const ReceiptQrService();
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

      final scan = await _scanWithCamera(controller);
      if (_flashOn) {
        await _setFlash(false);
      }
      final parsedReceipt = await widget.receiptParserService.parseText(
        scan.text,
      );
      final receipt = parsedReceipt.copyWith(qrCode: scan.qrCode);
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

  Future<_ReceiptScanResult> _scanWithCamera(
    CameraController controller,
  ) async {
    final previewSize = MediaQuery.sizeOf(context);
    final picture = await controller.takePicture();
    var qrCode = await _receiptQrService.scanImage(picture.path);
    final ocrImagePath = await ReceiptImageProcessor.prepareForOcr(
      imagePath: picture.path,
      previewSize: previewSize,
      cropToGuide: true,
    );
    qrCode ??= await _receiptQrService.scanImage(ocrImagePath);
    final text = await widget.ocrService.recognizeBillImage(ocrImagePath);
    return _ReceiptScanResult(text: text, qrCode: qrCode);
  }

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    if (receipt != null) {
      return _ReviewView(
        receipt: receipt,
        merchants: widget.merchants,
        onBack: () => setState(() => _receipt = null),
        onDone: (updatedReceipt) => Navigator.of(context).pop(updatedReceipt),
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

class _ReceiptScanResult {
  const _ReceiptScanResult({required this.text, required this.qrCode});

  final String text;
  final ReceiptQrCode? qrCode;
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

class _ReviewView extends StatefulWidget {
  const _ReviewView({
    required this.receipt,
    required this.merchants,
    required this.onBack,
    required this.onDone,
  });

  final Receipt receipt;
  final List<Merchant> merchants;
  final VoidCallback onBack;
  final ValueChanged<Receipt> onDone;

  @override
  State<_ReviewView> createState() => _ReviewViewState();
}

class _ReviewViewState extends State<_ReviewView> {
  late Receipt _receipt;
  late final bool _showMerchantPicker;

  @override
  void initState() {
    super.initState();
    _receipt = widget.receipt;
    _showMerchantPicker = widget.receipt.merchantName?.trim().isEmpty ?? true;
  }

  List<Merchant> get _activeMerchants {
    return widget.merchants
        .where(
          (merchant) =>
              merchant.active &&
              merchant.stampReceiptsEnabled &&
              merchant.products.any(
                (product) => product.active && product.stampReceiptsEnabled,
              ),
        )
        .toList(growable: false);
  }

  void _selectMerchant(String? merchantId) {
    if (merchantId == null) {
      return;
    }
    final merchant = _activeMerchants.firstWhere(
      (item) => item.id == merchantId,
    );
    setState(() {
      _receipt = _receipt.copyWith(
        merchantId: merchant.id,
        merchantSlug: merchant.slug,
        merchantName: merchant.name,
        merchantSelectedManually: true,
      );
    });
  }

  Future<void> _editItem(int index) async {
    final updated = await showModalBottomSheet<ReceiptItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _EditReceiptItemSheet(item: _receipt.items[index]),
    );

    if (!mounted || updated == null) {
      return;
    }

    final items = [..._receipt.items];
    items[index] = updated;
    setState(() => _receipt = _receipt.copyWith(items: items));
  }

  void _deleteItem(int index) {
    final items = [..._receipt.items]..removeAt(index);
    setState(() => _receipt = _receipt.copyWith(items: items));
  }

  void _save() {
    if (_receipt.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Keine Artikel erkannt. Bitte erneut scannen.'),
        ),
      );
      return;
    }
    widget.onDone(_receipt);
  }

  @override
  Widget build(BuildContext context) {
    final hasSummary =
        _showMerchantPicker ||
        _receipt.merchantName != null ||
        _receipt.billNumber != null ||
        _receipt.issuedAt != null ||
        _receipt.total != null ||
        _receipt.qrCode != null;
    final activeMerchants = _activeMerchants;
    final needsMerchant =
        _showMerchantPicker &&
        activeMerchants.isNotEmpty &&
        _receipt.merchantId == null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Artikel'),
        leading: IconButton(
          onPressed: widget.onBack,
          tooltip: 'Zurueck',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (hasSummary)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: _ReceiptSummary(
                  receipt: _receipt,
                  merchants: activeMerchants,
                  selectedMerchantId: _receipt.merchantId,
                  showMerchantPicker: _showMerchantPicker,
                  onMerchantSelected: _selectMerchant,
                ),
              ),
            Expanded(
              child:
                  _receipt.items.isEmpty
                      ? const _EmptyReceiptItems()
                      : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _receipt.items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = _receipt.items[index];
                          return _ReceiptItemTile(
                            item: item,
                            onEdit: () => _editItem(index),
                            onDelete: () => _deleteItem(index),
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
                        onPressed: widget.onBack,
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
                        onPressed:
                            needsMerchant || _receipt.items.isEmpty
                                ? null
                                : _save,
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

class _ReceiptSummary extends StatelessWidget {
  const _ReceiptSummary({
    required this.receipt,
    required this.merchants,
    required this.selectedMerchantId,
    required this.showMerchantPicker,
    required this.onMerchantSelected,
  });

  final Receipt receipt;
  final List<Merchant> merchants;
  final String? selectedMerchantId;
  final bool showMerchantPicker;
  final ValueChanged<String?> onMerchantSelected;

  @override
  Widget build(BuildContext context) {
    final selectedValue =
        merchants.any((merchant) => merchant.id == selectedMerchantId)
            ? selectedMerchantId
            : null;
    final rows = [
      if (!showMerchantPicker && receipt.merchantName != null)
        _SummaryLine(
          icon: Icons.storefront_rounded,
          label: 'Haendler',
          value: receipt.merchantName!,
        ),
      if (receipt.billNumber != null)
        _SummaryLine(
          icon: Icons.tag_rounded,
          label: 'Bon',
          value: receipt.billNumber!,
        ),
      if (receipt.issuedAt != null)
        _SummaryLine(
          icon: Icons.schedule_rounded,
          label: 'Datum',
          value: _formatReceiptDate(receipt.issuedAt!),
        ),
      if (receipt.total != null)
        _SummaryLine(
          icon: Icons.payments_rounded,
          label: 'Summe',
          value: '${_formatMoney(receipt.total!)} EUR',
        ),
      if (receipt.qrCode != null)
        _SummaryLine(
          icon: Icons.qr_code_rounded,
          label: 'QR',
          value: receipt.qrCode!.format ?? 'Erkannt',
        ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          if (showMerchantPicker) ...[
            DropdownButtonFormField<String>(
              value: selectedValue,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Haendler',
                prefixIcon: Icon(Icons.storefront_rounded),
              ),
              items: merchants
                  .map(
                    (merchant) => DropdownMenuItem<String>(
                      value: merchant.id,
                      child: Text(
                        merchant.city.isEmpty
                            ? merchant.name
                            : '${merchant.name}, ${merchant.city}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: merchants.isEmpty ? null : onMerchantSelected,
            ),
            if (rows.isNotEmpty) const SizedBox(height: 12),
          ],
          for (var index = 0; index < rows.length; index++) ...[
            rows[index],
            if (index < rows.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _ReceiptItemTile extends StatelessWidget {
  const _ReceiptItemTile({
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });

  final ReceiptItem item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_activity_rounded, color: appGold),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: appInk,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.quantity} x ${_formatMoney(item.unitPrice)} EUR',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: appInk.withValues(alpha: 0.68),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${_formatMoney(item.totalPrice)} EUR',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: appInk,
              fontWeight: FontWeight.w800,
            ),
          ),
          IconButton(
            onPressed: onEdit,
            tooltip: 'Bearbeiten',
            icon: const Icon(Icons.edit_rounded),
          ),
          IconButton(
            onPressed: onDelete,
            tooltip: 'Loeschen',
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _EmptyReceiptItems extends StatelessWidget {
  const _EmptyReceiptItems();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.receipt_long_rounded, size: 58, color: appGold),
            const SizedBox(height: 10),
            Text(
              'Keine Artikel erkannt',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: appInk,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditReceiptItemSheet extends StatefulWidget {
  const _EditReceiptItemSheet({required this.item});

  final ReceiptItem item;

  @override
  State<_EditReceiptItemSheet> createState() => _EditReceiptItemSheetState();
}

class _EditReceiptItemSheetState extends State<_EditReceiptItemSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _quantityController;
  late final TextEditingController _unitPriceController;
  late final TextEditingController _totalPriceController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.item.name);
    _quantityController = TextEditingController(
      text: widget.item.quantity.toString(),
    );
    _unitPriceController = TextEditingController(
      text: _formatMoney(widget.item.unitPrice),
    );
    _totalPriceController = TextEditingController(
      text: _formatMoney(widget.item.totalPrice),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _unitPriceController.dispose();
    _totalPriceController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final quantity = int.parse(_quantityController.text.trim());
    final unitPrice = _parseMoneyInput(_unitPriceController.text)!;
    final totalPrice = _parseMoneyInput(_totalPriceController.text)!;

    Navigator.of(context).pop(
      widget.item.copyWith(
        name: _nameController.text.trim(),
        quantity: quantity,
        unitPrice: unitPrice,
        totalPrice: totalPrice,
        userEdited: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Artikel',
                    prefixIcon: Icon(Icons.local_activity_rounded),
                  ),
                  validator:
                      (value) =>
                          value == null || value.trim().length < 2
                              ? 'Artikel fehlt'
                              : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _quantityController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Menge',
                    prefixIcon: Icon(Icons.numbers_rounded),
                  ),
                  validator: (value) {
                    final quantity = int.tryParse(value?.trim() ?? '');
                    if (quantity == null || quantity < 1) {
                      return 'Ungueltige Menge';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _unitPriceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Stueckpreis',
                    prefixIcon: Icon(Icons.payments_rounded),
                  ),
                  validator:
                      (value) =>
                          _parseMoneyInput(value ?? '') == null
                              ? 'Ungueltiger Preis'
                              : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _totalPriceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Gesamt',
                    prefixIcon: Icon(Icons.summarize_rounded),
                  ),
                  onFieldSubmitted: (_) => _submit(),
                  validator:
                      (value) =>
                          _parseMoneyInput(value ?? '') == null
                              ? 'Ungueltiger Preis'
                              : null,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Abbrechen'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: _submit,
                          icon: const Icon(Icons.check_rounded),
                          label: const Text('Speichern'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: appGold, size: 20),
        const SizedBox(width: 10),
        SizedBox(
          width: 74,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: appInk.withValues(alpha: 0.66),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: appInk,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

String _formatReceiptDate(DateTime value) {
  final local = value.toLocal();
  return '${_twoDigits(local.day)}.${_twoDigits(local.month)}.${local.year} '
      '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}

String _formatMoney(double value) {
  return value.toStringAsFixed(2).replaceAll('.', ',');
}

String _twoDigits(int value) {
  return value.toString().padLeft(2, '0');
}

double? _parseMoneyInput(String value) {
  var normalized = value.trim();
  if (normalized.isEmpty) {
    return null;
  }

  final lastComma = normalized.lastIndexOf(',');
  final lastDot = normalized.lastIndexOf('.');
  if (lastComma >= 0 && lastDot >= 0) {
    final decimalIndex = lastComma > lastDot ? lastComma : lastDot;
    final whole = normalized
        .substring(0, decimalIndex)
        .replaceAll(RegExp(r'[,.]'), '');
    final cents = normalized.substring(decimalIndex + 1);
    normalized = '$whole.$cents';
  } else if (lastComma >= 0) {
    normalized = normalized.replaceAll('.', '').replaceAll(',', '.');
  }

  final parsed = double.tryParse(normalized);
  if (parsed == null || parsed < 0) {
    return null;
  }
  return (parsed * 100).roundToDouble() / 100;
}
