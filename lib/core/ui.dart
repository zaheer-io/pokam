import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const ink = Color(0xff15251d);
const green = Color(0xff153e2d);
const cream = Color(0xfffaf9f2);
const muted = Color(0xff536158);
const line = Color(0xffe5e7dc);
const lime = Color(0xffd9f77b);
const lilac = Color(0xffebe5fa);
const mint = Color(0xffe6f2e6);
const peach = Color(0xffffe8d7);
const photoAsset = 'assets/images/kochi-chai.webp';
const displayFont = 'Red Hat Display';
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

String formatShortArea(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final parts = trimmed
      .split(',')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  while (parts.length > 2) {
    final last = parts.last.toLowerCase();
    if (last == 'india' || last == 'kerala' || last == 'karnataka') {
      parts.removeLast();
    } else {
      break;
    }
  }
  return parts.length > 2 ? parts.take(2).join(', ') : parts.join(', ');
}

class PokamChip extends StatelessWidget {
  const PokamChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    showCheckmark: false,
    selected: selected,
    avatar: icon == null ? null : Icon(icon, size: 16, color: ink),
    label: Text(
      label,
      style: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        color: ink,
      ),
    ),
    backgroundColor: Colors.white,
    selectedColor: lime,
    side: BorderSide(
      color: selected ? green : line,
      width: selected ? 1.5 : 1,
    ),
    onSelected: onSelected == null ? null : (_) => onSelected!(),
  );
}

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
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: cream,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: cream,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      contentTextStyle: TextStyle(color: Colors.white),
    ),
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontFamily: displayFont,
        fontSize: 36,
        height: 1.12,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      headlineSmall: TextStyle(
        fontFamily: displayFont,
        fontSize: 24,
        height: 1.23,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      headlineMedium: TextStyle(
        fontFamily: displayFont,
        fontSize: 29,
        height: 1.16,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      titleLarge: TextStyle(
        fontFamily: displayFont,
        fontSize: 21,
        height: 1.26,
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
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: green, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        minimumSize: const Size(48, 52),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
    physics: const AlwaysScrollableScrollPhysics(),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
    this.tone = Colors.white,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color tone;
  @override
  Widget build(BuildContext context) => Material(
    color: tone,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: tone == Colors.white
          ? const BorderSide(color: line)
          : BorderSide.none,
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
      const Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'pokam',
            maxLines: 1,
            style: TextStyle(
              fontFamily: displayFont,
              fontSize: 31,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.8,
            ),
          ),
        ),
      ),
    ],
  );
}

class PhotoBanner extends StatelessWidget {
  const PhotoBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.action,
  });
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(28),
    child: Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            photoAsset,
            fit: BoxFit.cover,
            alignment: const Alignment(.6, -.2),
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const ColoredBox(color: green),
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xf5132a1d),
                  Color(0xd3132a1d),
                  Color(0x33132a1d),
                ],
                stops: [0, .40, 1],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.headlineLarge!
                    .copyWith(color: Colors.white),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      ],
    ),
  );
}

class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.tone = lime,
    this.size = 44,
    this.color = ink,
  });
  final IconData icon;
  final Color tone;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: tone,
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: Icon(icon, size: size * .52, color: color),
  );
}

class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = 12,
  });
  final double width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween<double>(begin: 0.45, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    ),
    child: Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: line,
        borderRadius: BorderRadius.circular(widget.radius),
      ),
    ),
  );
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 4, this.padding = 16});
  final int count;
  final double padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(padding),
    child: Column(
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const SkeletonBox(width: 44, height: 44, radius: 14),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(
                          width: i.isEven ? 180 : 140,
                          height: 14,
                          radius: 8,
                        ),
                        const SizedBox(height: 8),
                        const SkeletonBox(height: 11, radius: 6),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class SkeletonHome extends StatelessWidget {
  const SkeletonHome({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Row(
          children: [
            SkeletonBox(width: 96, height: 24, radius: 8),
            Spacer(),
            SkeletonBox(width: 108, height: 28, radius: 99),
          ],
        ),
        const SizedBox(height: 16),
        const SkeletonBox(height: 138, radius: 22),
        const SizedBox(height: 14),
        const SkeletonBox(height: 48, radius: 16),
        const SizedBox(height: 12),
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SkeletonBox(width: 68, height: 32, radius: 99),
            SkeletonBox(width: 74, height: 32, radius: 99),
            SkeletonBox(width: 66, height: 32, radius: 99),
          ],
        ),
        const SizedBox(height: 18),
        const SkeletonList(count: 3, padding: 0),
      ],
    ),
  );
}

class ScreenIntro extends StatelessWidget {
  const ScreenIntro({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.tone = lime,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color tone;

  @override
  Widget build(BuildContext context) => Panel(
    tone: tone,
    child: Row(
      children: [
        IconTile(icon, tone: Colors.white, size: 48),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!),
              ],
            ],
          ),
        ),
      ],
    ),
  );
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
