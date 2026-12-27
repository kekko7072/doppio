import 'package:material_ui/material_ui.dart';

import 'device/library.dart';
import 'ui/connect_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(DoppioApp(library: await Library.load()));
}

class DoppioApp extends StatelessWidget {
  const DoppioApp({super.key, required this.library});
  final Library library;

  static ThemeData _theme(Brightness b) => ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0066CC),
          primary: b == Brightness.light ? const Color(0xFF0066CC) : null,
          brightness: b,
        ),
      );

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Doppio by vezz.io',
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        home: ConnectPage(library: library),
      );
}
