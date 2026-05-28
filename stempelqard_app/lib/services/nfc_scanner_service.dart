import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:nfc_manager/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager_ndef/nfc_manager_ndef.dart';

import '../models/nfc_tag_scan.dart';

enum NfcListenStatus { stopped, starting, listening, unsupported, error }

class NfcListenResult {
  const NfcListenResult({required this.status, this.message});

  final NfcListenStatus status;
  final String? message;
}

class NfcScannerService {
  bool _listening = false;
  NfcTagScan? _lastScan;

  bool get isListening => _listening;

  Future<NfcListenResult> startListening({
    required Future<void> Function(NfcTagScan scan) onScan,
    void Function(String message)? onSessionNote,
  }) async {
    if (_listening) {
      return const NfcListenResult(status: NfcListenStatus.listening);
    }

    try {
      final available = await NfcManager.instance.isAvailable();
      if (!available) {
        return const NfcListenResult(
          status: NfcListenStatus.unsupported,
          message: 'NFC ist auf diesem Geraet nicht verfuegbar.',
        );
      }

      await NfcManager.instance.startSession(
        pollingOptions: const {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
          NfcPollingOption.iso18092,
        },
        alertMessageIos: 'Bereit fuer Stempel',
        invalidateAfterFirstReadIos: false,
        noPlatformSoundsAndroid: false,
        onSessionErrorIos: (error) {
          _listening = false;
          onSessionNote?.call(error.message);
        },
        onDiscovered: (tag) async {
          final scan = await _scanFromTag(tag);
          if (_isDuplicate(scan)) {
            return;
          }
          _lastScan = scan;
          await onScan(scan);
        },
      );
      _listening = true;
      return const NfcListenResult(status: NfcListenStatus.listening);
    } catch (error) {
      _listening = false;
      return NfcListenResult(
        status: NfcListenStatus.error,
        message: error.toString(),
      );
    }
  }

  Future<void> stopListening() async {
    if (!_listening) {
      return;
    }

    try {
      await NfcManager.instance.stopSession();
    } catch (_) {
      // Plugin calls can fail in tests or unsupported host platforms.
    } finally {
      _listening = false;
    }
  }

  Future<NfcTagScan> _scanFromTag(NfcTag tag) async {
    final ndef = Ndef.from(tag);
    final message = ndef?.cachedMessage ?? await ndef?.read();
    final payload = _decodeMessage(message) ?? tag.toString();
    return NfcTagScan(
      tagId: 'nfc-${payload.hashCode.abs()}',
      payload: payload,
      data: _parsePayload(payload),
      scannedAt: DateTime.now(),
    );
  }

  bool _isDuplicate(NfcTagScan scan) {
    final last = _lastScan;
    if (last == null) {
      return false;
    }
    final samePayload = last.payload == scan.payload;
    final closeTogether =
        scan.scannedAt.difference(last.scannedAt).inMilliseconds < 1800;
    return samePayload && closeTogether;
  }

  String? _decodeMessage(NdefMessage? message) {
    if (message == null || message.records.isEmpty) {
      return null;
    }

    final decoded = <String>[];
    for (final record in message.records) {
      final value = _decodeRecord(record);
      if (value != null && value.trim().isNotEmpty) {
        decoded.add(value.trim());
      }
    }
    return decoded.isEmpty ? null : decoded.join('\n');
  }

  String? _decodeRecord(NdefRecord record) {
    final type = ascii.decode(record.type, allowInvalid: true);
    if (record.typeNameFormat == TypeNameFormat.wellKnown && type == 'T') {
      return _decodeTextPayload(record.payload);
    }
    if (record.typeNameFormat == TypeNameFormat.wellKnown && type == 'U') {
      return _decodeUriPayload(record.payload);
    }
    if (record.payload.isEmpty) {
      return null;
    }
    return utf8.decode(record.payload, allowMalformed: true);
  }

  String _decodeTextPayload(Uint8List payload) {
    if (payload.isEmpty) {
      return '';
    }
    final languageCodeLength = payload.first & 0x3f;
    final textStart = 1 + languageCodeLength;
    if (payload.length <= textStart) {
      return '';
    }
    return utf8.decode(payload.sublist(textStart), allowMalformed: true);
  }

  String _decodeUriPayload(Uint8List payload) {
    if (payload.isEmpty) {
      return '';
    }
    const prefixes = <String>[
      '',
      'http://www.',
      'https://www.',
      'http://',
      'https://',
    ];
    final prefix =
        payload.first < prefixes.length ? prefixes[payload.first] : '';
    return prefix + utf8.decode(payload.sublist(1), allowMalformed: true);
  }

  Map<String, String> _parsePayload(String payload) {
    final data = <String, String>{};
    final uri = Uri.tryParse(payload);
    if (uri != null && uri.queryParameters.isNotEmpty) {
      data.addAll(uri.queryParameters);
    }

    if (payload.contains('%')) {
      final parts = payload.split('%');
      if (parts.length >= 2) {
        final merchant =
            parts.first.length > 3 ? parts.first.substring(3) : parts.first;
        data['merchant'] = merchant;
        data['product'] = parts[1];
      }
    }

    for (final part in payload.split(RegExp(r'[;,]'))) {
      final keyValue = part.split('=');
      if (keyValue.length == 2) {
        data[keyValue[0].trim()] = keyValue[1].trim();
      }
    }

    return data;
  }
}
