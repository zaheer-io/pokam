import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const ink = Color(0xff172e26);
const green = Color(0xff174b39);
const cream = Color(0xfff7f7ef);
const muted = Color(0xff52635b);
const line = Color(0xffe2e6dd);
const lime = Color(0xffddf09d);
const danger = Color(0xffa72c2c);

String tr(BuildContext context, String en, String ml) =>
    Localizations.localeOf(context).languageCode == 'ml' ? ml : en;

const categories = {
  'chai': (
    'Chai',
    'ചായ',
    Icons.coffee_rounded,
    Color(0xfff4d9b4),
    'chai chaya tea ചായ',
  ),
  'turf': (
    'Turf',
    'ടർഫ്',
    Icons.sports_soccer_rounded,
    Color(0xffdbe6af),
    'football turf kalikkan കളി',
  ),
  'study': (
    'Study',
    'പഠനം',
    Icons.menu_book_rounded,
    Color(0xffe2ddf3),
    'study library padikkan പഠനം',
  ),
  'ride': (
    'Ride',
    'യാത്ര',
    Icons.two_wheeler_rounded,
    Color(0xffd6e9ee),
    'bike ride yathra യാത്ര',
  ),
  'beach': (
    'Beach',
    'കടൽത്തീരം',
    Icons.waves_rounded,
    Color(0xffd7e9e0),
    'walk beach kadal കടൽ',
  ),
  'indoor': (
    'Indoor',
    'ഇൻഡോർ',
    Icons.casino_outlined,
    Color(0xfff3dccc),
    'board games cafe movie gaming kalikkan',
  ),
  'festival': (
    'Festival',
    'ഉത്സവം',
    Icons.celebration_outlined,
    Color(0xfff5e3b7),
    'temple church mosque utsavam festival',
  ),
  'monsoon': (
    'Monsoon',
    'മഴക്കാലം',
    Icons.umbrella_outlined,
    Color(0xffd5e5ed),
    'monsoon mazhakkaalam trip മഴ',
  ),
};

String categoryName(BuildContext context, String key) {
  final item = categories[key]!;
  return tr(context, item.$1, item.$2);
}

String planTime(BuildContext context, DateTime time) {
  final now = DateTime.now();
  final date = DateUtils.dateOnly(time);
  final timeLabel = MaterialLocalizations.of(context)
      .formatTimeOfDay(TimeOfDay.fromDateTime(time));
  final day = date == DateUtils.dateOnly(now)
      ? tr(context, 'Today', 'ഇന്ന്')
      : date == DateUtils.dateOnly(now.add(const Duration(days: 1)))
      ? tr(context, 'Tomorrow', 'നാളെ')
      : DateFormat('MMM d').format(time);
  return '$day · $timeLabel';
}

ThemeData pokamTheme() {
  final colors = ColorScheme.fromSeed(seedColor: green).copyWith(
    primary: green,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    outline: line,
    secondaryContainer: lime,
    onSecondaryContainer: ink,
    error: danger,
    onError: Colors.white,
  );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: cream,
    appBarTheme: const AppBarTheme(
      backgroundColor: cream,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: ink,
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w800,
      ),
    ),
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
        fontSize: 24,
        height: 30 / 24,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      titleLarge: TextStyle(
        fontSize: 19,
        height: 25 / 19,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        height: 23 / 17,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 23 / 16, color: ink),
      bodyMedium: TextStyle(fontSize: 15, height: 22 / 15, color: ink),
      bodySmall: TextStyle(fontSize: 14, height: 20 / 14, color: muted),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        minimumSize: const Size(48, 48),
        side: const BorderSide(color: line),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: lime,
      side: const BorderSide(color: line),
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(color: ink, fontWeight: FontWeight.w600),
    ),
    dividerColor: line,
  );
}

/// Shared secondary screen header that always renders an explicit Back (or Close)
/// control — even when a screen is opened directly without navigation history.
class SecondaryAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SecondaryAppBar({
    super.key,
    required this.title,
    this.actions,
    this.isModal = false,
    this.onBack,
    this.onFallback,
  });

  final String title;
  final List<Widget>? actions;
  final bool isModal;
  final VoidCallback? onBack;
  final VoidCallback? onFallback;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final tooltip = isModal
        ? tr(context, 'Close', 'അടയ്ക്കുക')
        : tr(context, 'Back', 'മടങ്ങുക');
    return AppBar(
      automaticallyImplyLeading: false,
      leading: IconButton(
        tooltip: tooltip,
        icon: Icon(isModal ? Icons.close_rounded : Icons.arrow_back_rounded),
        onPressed: () {
          FocusManager.instance.primaryFocus?.unfocus();
          if (onBack != null) {
            onBack!();
            return;
          }
          final nav = Navigator.of(context);
          if (nav.canPop()) {
            nav.maybePop();
          } else {
            onFallback?.call();
          }
        },
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: actions,
    );
  }
}

class Content extends StatelessWidget {
  const Content({
    super.key,
    required this.children,
    this.width = 660,
    this.controller,
  });
  final List<Widget> children;
  final double width;
  final ScrollController? controller;
  @override
  Widget build(BuildContext context) => ListView(
    controller: controller,
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
    children: [
      Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ],
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: line),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: green,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.arrow_outward_rounded, size: 21, color: lime),
      ),
      const SizedBox(width: 9),
      const Text(
        'pokam',
        style: TextStyle(
          fontSize: 31,
          fontWeight: FontWeight.w900,
          letterSpacing: -1.8,
        ),
      ),
    ],
  );
}

class HeroBanner extends StatelessWidget {
  const HeroBanner({super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: ColoredBox(
      color: green,
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _Rings())),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.bolt_rounded, color: lime, size: 16),
                    const SizedBox(width: 4),
                    Text(
                      tr(context, 'NEXT 48 HOURS', 'അടുത്ത 48 മണിക്കൂർ'),
                      style: const TextStyle(
                        color: lime,
                        fontSize: 11,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  tr(context, 'Got a little\ntime?', 'കുറച്ച് സമയം\nഉണ്ടോ?'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 37,
                    height: 1.02,
                    letterSpacing: -1.8,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tr(
                    context,
                    'Find a plan and head out.',
                    'ഒരു പ്ലാൻ കണ്ടെത്തി പോകാം.',
                  ),
                  style: const TextStyle(
                    color: Color(0xffeff5e7),
                    fontSize: 14,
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

class _Rings extends CustomPainter {
  const _Rings();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width - 42, size.height * .45);
    for (var radius = 24.0; radius < 150; radius += 20) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = const Color(0x33cfe7a6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    for (var index = 0; index < 3; index++) {
      final angle = index * 2.26 + .58;
      final point =
          center + Offset(math.cos(angle), math.sin(angle)) * (44 + index * 20);
      canvas.drawCircle(point, index == 0 ? 7 : 4, Paint()..color = lime);
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.22);
    final pin = Path()
      ..moveTo(0, 23)
      ..cubicTo(-6, 12, -17, 4, -17, -6)
      ..arcToPoint(const Offset(17, -6), radius: const Radius.circular(17))
      ..cubicTo(17, 4, 6, 12, 0, 23)
      ..close();
    canvas.drawPath(pin, Paint()..color = lime);
    canvas.drawCircle(const Offset(0, -6), 6, Paint()..color = green);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Future<void> guard(BuildContext context, Future<void> Function() task) async {
  try {
    await task();
  } catch (error) {
    if (context.mounted) {
      final message = switch (error) {
        StateError e => e.message,
        PostgrestException e => e.message,
        AuthException e => e.message,
        _ => error.toString(),
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
