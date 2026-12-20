import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/repository.dart';
import 'ui.dart';

typedef MapPoint = ({double lat, double lng});

class AreaMap extends StatefulWidget {
  const AreaMap({
    super.key,
    this.plans = const [],
    this.open,
    this.select,
    this.point,
    this.center,
  });
  final List<PokamData> plans;
  final ValueChanged<PokamData>? open;
  final ValueChanged<MapPoint>? select;
  final MapPoint? point;
  final MapPoint? center;
  @override
  State<AreaMap> createState() => _AreaMapState();
}

enum _MapStyle {
  standard(
    'Standard',
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    '© OpenStreetMap contributors',
    Color(0xffe3e8d9),
  ),
  light(
    'Light',
    'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
    '© OpenStreetMap · © CARTO',
    Color(0xfff2efe9),
  ),
  dark(
    'Dark',
    'https://a.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png',
    '© OpenStreetMap · © CARTO',
    Color(0xff1e2226),
  );

  const _MapStyle(this.label, this.template, this.attribution, this.bg);
  final String label;
  final String template;
  final String attribution;
  final Color bg;

  String url(int z, int x, int y) => template
      .replaceAll('{z}', '$z')
      .replaceAll('{x}', '$x')
      .replaceAll('{y}', '$y');
}

class _AreaMapState extends State<AreaMap> {
  static const MapPoint _kochiFallback = (lat: 9.9312, lng: 76.2673);
  late int zoom = widget.center == null ? 12 : 13;
  _MapStyle style = _MapStyle.standard;
  MapPoint get mapCenter => widget.center ?? _kochiFallback;

  @override
  void didUpdateWidget(covariant AreaMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.center != widget.center) {
      pan = Offset.zero;
      zoom = widget.center == null ? 12 : 13;
    }
  }

  Offset pan = Offset.zero;
  int _zoomAtScaleStart = 12;
  double get world => 256.0 * (1 << zoom);

  Offset pixel(double lat, double lng) {
    final sine = math.sin(lat.clamp(-85.0511, 85.0511) * math.pi / 180);
    return Offset(
      (lng + 180) / 360 * world,
      (.5 - math.log((1 + sine) / (1 - sine)) / (4 * math.pi)) * world,
    );
  }

  MapPoint coordinate(Offset p) => (
    lat:
        (2 * math.atan(math.exp((.5 - p.dy / world) * 2 * math.pi)) -
            math.pi / 2) *
        180 /
        math.pi,
    lng: ((p.dx / world * 360) % 360) - 180,
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 312,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: LayoutBuilder(
        builder: (context, box) {
          final origin =
              pixel(mapCenter.lat, mapCenter.lng) -
              Offset(box.maxWidth / 2, box.maxHeight / 2) -
              pan;
          final startX = (origin.dx / 256).floor();
          final startY = (origin.dy / 256).floor();
          final endX = ((origin.dx + box.maxWidth) / 256).floor();
          final endY = ((origin.dy + box.maxHeight) / 256).floor();
          Widget pin(
            double lat,
            double lng,
            IconData icon,
            VoidCallback? onTap,
          ) {
            final projected = pixel(lat, lng) - origin;
            final at = Offset(
              (projected.dx - box.maxWidth / 2 + world / 2) % world - world / 2 + box.maxWidth / 2,
              projected.dy,
            );
            return Positioned(
              left: at.dx - 20,
              top: at.dy - 40,
              child: InkWell(
                onTap: onTap,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: green,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
              ),
            );
          }

          return GestureDetector(
            onScaleStart: (_) {
              _zoomAtScaleStart = zoom;
            },
            onScaleUpdate: (details) => setState(() {
              // 1-finger or 2-finger pan
              pan = Offset(
                (pan.dx + details.focalPointDelta.dx).remainder(world).toDouble(),
                (pan.dy + details.focalPointDelta.dy).clamp(
                  pixel(mapCenter.lat, mapCenter.lng).dy - world,
                  pixel(mapCenter.lat, mapCenter.lng).dy,
                ),
              );
              // Smooth 2-finger pinch to zoom anchored around view center
              if (details.pointerCount >= 2) {
                final deltaZoom =
                    (math.log(details.scale.clamp(0.1, 10.0)) / math.ln2)
                        .round();
                final nextZoom = (_zoomAtScaleStart + deltaZoom).clamp(3, 18);
                if (nextZoom != zoom) {
                  final factor = math.pow(2, nextZoom - zoom).toDouble();
                  zoom = nextZoom;
                  pan = pan * factor;
                }
              }
            }),
            onTapUp: widget.select == null
                ? null
                : (event) =>
                      widget.select!(coordinate(event.localPosition + origin)),
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: style.bg)),
                for (var x = startX; x <= endX; x++)
                  for (
                    var y = startY.clamp(0, 1 << zoom);
                    y <= endY && y < 1 << zoom;
                    y++
                  )
                    Positioned(
                      left: x * 256 - origin.dx,
                      top: y * 256 - origin.dy,
                      child: Image.network(
                        style.url(zoom, x % (1 << zoom), y),
                        headers: const {
                          'User-Agent': 'Pokam/0.5 (Location Picker)',
                        },
                        width: 256,
                        height: 256,
                        errorBuilder: (_, _, _) => Container(
                          width: 256,
                          height: 256,
                          decoration: BoxDecoration(
                            border: Border.all(color: line),
                          ),
                        ),
                      ),
                    ),
                for (final plan in widget.plans)
                  if (plan['lat'] is num && plan['lng'] is num)
                    pin(
                      (plan['lat'] as num).toDouble(),
                      (plan['lng'] as num).toDouble(),
                      categories[plan['category']]!.$3,
                      () => widget.open?.call(plan),
                    ),
                if (widget.point case final point?)
                  pin(point.lat, point.lng, Icons.place_rounded, null),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(99),
                    elevation: 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final variant in _MapStyle.values)
                            InkWell(
                              borderRadius: BorderRadius.circular(99),
                              onTap: () => setState(() => style = variant),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: style == variant
                                      ? lime
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  variant.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: style == variant
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: ink,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: Column(
                    children: [
                      IconButton.filledTonal(
                        tooltip: tr(context, 'Zoom in', 'വലുതാക്കുക'),
                        onPressed: zoom >= 18
                            ? null
                            : () => setState(() {
                                zoom++;
                                pan *= 2;
                              }),
                        icon: const Icon(Icons.add),
                      ),
                      IconButton.filledTonal(
                        tooltip: tr(context, 'Zoom out', 'ചെറുതാക്കുക'),
                        onPressed: zoom <= 3
                            ? null
                            : () => setState(() {
                                zoom--;
                                pan /= 2;
                              }),
                        icon: const Icon(Icons.remove),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.9),
                    child: InkWell(
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text(
                          style.attribution,
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
