import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/app_constants.dart';
import '../services/django_api_service.dart';

class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final _api = DjangoApiService();
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _scanned = false;
  bool _loading = false;
  bool _success = false;
  String? _message;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_scanned) return;
    final barcodes = capture.barcodes
        .where((barcode) => barcode.rawValue?.isNotEmpty == true);
    if (barcodes.isEmpty) return;
    final rawValue = barcodes.first.rawValue!;
    _scanned = true;
    unawaited(_submitQr(rawValue));
  }

  Future<void> _submitQr(String rawValue) async {
    if (mounted) {
      setState(() {
        _loading = true;
        _message = null;
      });
    }
    try {
      await _controller.stop();
      final decoded = jsonDecode(rawValue);
      if (decoded is! Map ||
          decoded['session_id'] is! num ||
          decoded['token'] is! String) {
        throw const FormatException(
            'رمز QR لا يحتوي على بيانات جلسة حضور صالحة');
      }
      final response = await _api.scanAttendance(
        (decoded['session_id'] as num).toInt(),
        decoded['token'] as String,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _success = true;
        _message = response['message']?.toString() ?? 'تم تسجيل حضورك بنجاح';
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _success = false;
        _message = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _success = false;
        _message = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _scanAgain() async {
    setState(() {
      _scanned = false;
      _loading = false;
      _success = false;
      _message = null;
    });
    try {
      await _controller.start();
    } catch (error) {
      if (!mounted) return;
      setState(() => _message = 'تعذر تشغيل الكاميرا: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('مسح رمز الحضور',
            style: TextStyle(color: kDark, fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'وجّه الكاميرا إلى رمز QR المعروض لدى الأستاذ',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: kDark, fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 1,
              child: MobileScanner(
                controller: _controller,
                onDetect: _onDetect,
                errorBuilder: (context, error) => ColoredBox(
                  color: Colors.black87,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.no_photography_outlined,
                              color: Colors.white, size: 42),
                          const SizedBox(height: 12),
                          Text(
                            error.errorDetails?.message ??
                                'تعذر فتح الكاميرا (${error.errorCode.name}). تحقق من إذن الكاميرا واستخدم اتصالاً آمناً.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _scanAgain,
                            icon: const Icon(Icons.refresh),
                            label: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                overlayBuilder: (context, constraints) => Center(
                  child: Container(
                    width: constraints.maxWidth * 0.72,
                    height: constraints.maxWidth * 0.72,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_loading) ...[
            const SizedBox(height: 18),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            const Text('جارٍ التحقق من الرمز وتسجيل الحضور...',
                textAlign: TextAlign.center),
          ],
          if (_message != null) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _success ? Colors.green.shade50 : Colors.red.shade50,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    _success ? Icons.check_circle_outline : Icons.error_outline,
                    color:
                        _success ? Colors.green.shade700 : Colors.red.shade700,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _message!,
                      style: TextStyle(
                        color: _success
                            ? Colors.green.shade800
                            : Colors.red.shade800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_success)
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.done),
                label: const Text('إنهاء'),
              )
            else
              OutlinedButton.icon(
                onPressed: _scanAgain,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('مسح رمز آخر'),
              ),
          ],
          const SizedBox(height: 12),
          const Text(
            'إذا رفض المتصفح إذن الكاميرا، اسمح به من إعدادات الموقع ثم أعد المحاولة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
