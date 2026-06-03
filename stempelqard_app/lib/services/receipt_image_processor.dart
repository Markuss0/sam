import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

class ReceiptImageProcessor {
  const ReceiptImageProcessor._();

  static Future<String> prepareForOcr({
    required String imagePath,
    required ui.Size previewSize,
    bool cropToGuide = true,
  }) async {
    final source = File(imagePath);
    if (!await source.exists()) {
      return imagePath;
    }

    ui.Image? decodedImage;
    ui.Picture? picture;
    ui.Image? outputImage;
    try {
      final bytes = await source.readAsBytes();
      final rawImage = await _decodeImage(bytes);
      decodedImage = await _normalizeOrientationForPreview(
        rawImage,
        previewSize,
      );
      if (!identical(rawImage, decodedImage)) {
        rawImage.dispose();
      }
      final imageSize = ui.Size(
        decodedImage.width.toDouble(),
        decodedImage.height.toDouble(),
      );

      final cropRect =
          cropToGuide
              ? _cropRectForReceiptGuide(imageSize, previewSize)
              : ui.Rect.fromLTWH(0, 0, imageSize.width, imageSize.height);
      if (cropRect.width < 32 || cropRect.height < 32) {
        return imagePath;
      }

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final outputSize = ui.Size(cropRect.width, cropRect.height);
      final destination = ui.Rect.fromLTWH(
        0,
        0,
        outputSize.width,
        outputSize.height,
      );
      canvas.drawImageRect(
        decodedImage,
        cropRect,
        destination,
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );

      picture = recorder.endRecording();
      outputImage = await picture.toImage(
        outputSize.width.round(),
        outputSize.height.round(),
      );
      final outputBytes = await outputImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (outputBytes == null) {
        return imagePath;
      }

      final outputPath =
          '${source.parent.path}${Platform.pathSeparator}'
          'sam_receipt_ocr_${DateTime.now().microsecondsSinceEpoch}.png';
      await File(
        outputPath,
      ).writeAsBytes(outputBytes.buffer.asUint8List(), flush: true);
      return outputPath;
    } catch (_) {
      return imagePath;
    } finally {
      decodedImage?.dispose();
      outputImage?.dispose();
      picture?.dispose();
    }
  }

  static Future<ui.Image> _decodeImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  static Future<ui.Image> _normalizeOrientationForPreview(
    ui.Image image,
    ui.Size previewSize,
  ) async {
    final previewPortrait = previewSize.height >= previewSize.width;
    final imagePortrait = image.height >= image.width;
    if (previewPortrait == imagePortrait) {
      return image;
    }

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final outputWidth = image.height;
    final outputHeight = image.width;

    canvas.translate(outputWidth.toDouble(), 0);
    canvas.rotate(math.pi / 2);
    canvas.drawImage(
      image,
      ui.Offset.zero,
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );

    final picture = recorder.endRecording();
    final rotated = await picture.toImage(outputWidth, outputHeight);
    picture.dispose();
    return rotated;
  }

  static ui.Rect _cropRectForReceiptGuide(
    ui.Size imageSize,
    ui.Size previewSize,
  ) {
    final guideRect = receiptGuideRectFor(previewSize);
    final previewAspectRatio = previewSize.width / previewSize.height;
    final imageAspectRatio = imageSize.width / imageSize.height;

    var visibleWidth = imageSize.width;
    var visibleHeight = visibleWidth / previewAspectRatio;
    if (visibleHeight > imageSize.height) {
      visibleHeight = imageSize.height;
      visibleWidth = visibleHeight * previewAspectRatio;
    }

    final visibleLeft = (imageSize.width - visibleWidth) / 2;
    final visibleTop = (imageSize.height - visibleHeight) / 2;
    final xScale = visibleWidth / previewSize.width;
    final yScale = visibleHeight / previewSize.height;

    final crop = ui.Rect.fromLTRB(
      visibleLeft + guideRect.left * xScale,
      visibleTop + guideRect.top * yScale,
      visibleLeft + guideRect.right * xScale,
      visibleTop + guideRect.bottom * yScale,
    );

    final imageBounds = ui.Rect.fromLTWH(
      0,
      0,
      imageSize.width,
      imageSize.height,
    );

    if ((imageAspectRatio - previewAspectRatio).abs() > 1.2) {
      return imageBounds;
    }

    return crop.intersect(imageBounds);
  }
}

ui.Rect receiptGuideRectFor(ui.Size size) {
  final horizontalInset = (size.width * 0.10).clamp(24.0, 44.0).toDouble();
  final guideWidth = size.width - horizontalInset * 2;
  final guideHeight =
      (guideWidth * 1.42)
          .clamp(size.height * 0.46, size.height * 0.58)
          .toDouble();
  final top = size.height * 0.17;
  return ui.Rect.fromLTWH(horizontalInset, top, guideWidth, guideHeight);
}
