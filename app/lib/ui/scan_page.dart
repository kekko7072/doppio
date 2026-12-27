import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Reads one QR code or barcode and returns its text.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _done = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Scan a code')),
        body: MobileScanner(
          onDetect: (found) {
            final text = found.barcodes.map((b) => b.rawValue).nonNulls.firstOrNull;
            if (text == null || _done) return;
            _done = true;
            Navigator.pop(context, text);
          },
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(error.errorCode == MobileScannerErrorCode.permissionDenied
                  ? 'Allow the camera for Doppio in the phone\'s settings.'
                  : 'The camera is not available.'),
            ),
          ),
        ),
      );
}
