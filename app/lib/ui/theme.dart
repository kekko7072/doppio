import 'package:material_ui/material_ui.dart';

/// The rules are in brand/README.md.
abstract final class Brand {
  static const blue = Color(0xFF0066CC), ink = Color(0xFF1D1D1F), grey = Color(0xFF6E6E73);
  static const line = Color(0xFFD2D2D7), pale = Color(0xFFF5F5F7), connected = Color(0xFF34C759);
}

ThemeData doppioTheme(Brightness b) {
  final light = b == Brightness.light;
  final ink = light ? Brand.ink : const Color(0xFFF5F5F7), soft = light ? Brand.grey : const Color(0xFFA1A1A6);
  final pale = light ? Brand.pale : const Color(0xFF2C2C2E), back = light ? Colors.white : const Color(0xFF161617);
  final press = light ? Brand.blue : const Color(0xFF4DA3FF), onPress = light ? Colors.white : Brand.ink;
  final colors = ColorScheme.fromSeed(seedColor: Brand.blue, brightness: b).copyWith(
    primary: press,
    onPrimary: onPress,
    surface: back,
    onSurface: ink,
    onSurfaceVariant: soft,
    surfaceContainerHighest: pale,
    outlineVariant: light ? Brand.line : const Color(0xFF48484A),
  );
  const pill = StadiumBorder(), label = TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -.2);
  const size = Size(64, 52);
  TextStyle title(double s) => TextStyle(fontSize: s, fontWeight: FontWeight.w700, letterSpacing: s * -.03, height: 1.1, color: ink);
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: back,
    textTheme: TextTheme(
      headlineMedium: title(32),
      titleLarge: title(21),
      titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -.2, color: ink),
      bodyLarge: TextStyle(fontSize: 17, height: 1.45, letterSpacing: -.2, color: ink),
      bodyMedium: TextStyle(fontSize: 16, height: 1.45, letterSpacing: -.2, color: ink),
      bodySmall: TextStyle(fontSize: 14, height: 1.45, letterSpacing: 0, color: soft),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Brand.blue,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -.6, color: Colors.white),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: size, shape: pill, textStyle: label)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: size, shape: pill, textStyle: label, side: BorderSide(color: press, width: 1.5)),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: label.copyWith(fontSize: 16))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: pale,
      contentPadding: const EdgeInsets.all(18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: press, width: 2)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: back,
      surfaceTintColor: Colors.transparent,
      indicatorColor: press.withValues(alpha: .12),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? press : soft)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
            color: s.contains(WidgetState.selected) ? press : soft,
          )),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  );
}

/// The logo: two shapes joined into one. Same geometry as brand/mark-*.svg.
class Mark extends StatelessWidget {
  const Mark({super.key, this.height = 22, this.color = Colors.white});
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(height * 624 / 444, height), painter: _MarkPainter(color));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / 444);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 64;
    for (final x in [32.0, 212.0]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 32, 380, 380), const Radius.circular(96)), line);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}

/// A scrolling page that stays readable on wide screens.
class PageList extends StatelessWidget {
  const PageList({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final side = box.maxWidth > 720 ? (box.maxWidth - 680) / 2 : 20.0;
          return ListView(padding: EdgeInsets.fromLTRB(side, 24, side, 32), children: [
            if (title case final t?) ...[
              Text(t, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 20),
            ],
            ...children,
          ]);
        },
      );
}

/// A pale rounded row, optionally marked as the chosen one.
class Tile extends StatelessWidget {
  const Tile({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap, this.chosen = false});
  final Widget? leading, trailing;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme, t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: c.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: chosen ? BorderSide(color: c.primary, width: 2) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
          leading: leading,
          title: Text(title, style: t.titleMedium),
          subtitle: subtitle == null ? null : Text(subtitle!, style: t.bodySmall),
          trailing: trailing,
          onTap: onTap,
        ),
      ),
    );
  }
}
