import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class OcrService {
  Future<String> recognizeBillImage(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final image = InputImage.fromFilePath(imagePath);
      final recognized = await recognizer.processImage(image);
      final text = recognized.text.trim();
      if (text.isNotEmpty) {
        return text;
      }
      throw const OcrException('OCR konnte keinen Text erkennen.');
    } on OcrException {
      rethrow;
    } catch (_) {
      throw const OcrException('OCR konnte die Rechnung nicht lesen.');
    } finally {
      await recognizer.close();
    }
  }
}

class OcrException implements Exception {
  const OcrException(this.message);

  final String message;

  @override
  String toString() => message;
}
