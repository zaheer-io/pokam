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
  });
  final List<PokamData> plans;
  final ValueChanged<PokamData>? open;
  final ValueChanged<MapPoint>? select;
  final MapPoint? point;
  @override
  State<AreaMap> createState() => _AreaMapState();
}

class _AreaMapState extends State<AreaMap> {
  int zoom = 12;
  Offset pan = Offset.zero;
  double get world => 256.0 * (1 << zoom);

  Offset pixel(double lat, double lng) {
    final sine = math.sin(lat * math.pi / 180);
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
    lng: p.dx / world * 360 - 180,
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 312,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: LayoutBuilder(
        builder: (context, box) {
          final origin =
              pixel(kakkanadLat, kakkanadLng) -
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
            final at = pixel(lat, lng) - origin;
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
            onPanUpdate: (event) => setState(() {
              pan = Offset(
                (pan.dx + event.delta.dx).clamp(-1800, 1800),
                (pan.dy + event.delta.dy).clamp(-1800, 1800),
              );
            }),
            onTapUp: widget.select == null
                ? null
                : (event) =>
                      widget.select!(coordinate(event.localPosition + origin)),
            child: Stack(
              children: [
                const Positioned.fill(
                  child: ColoredBox(color: Color(0xffe3e8d9)),
                ),
                for (var x = startX; x <= endX; x++)
                  for (var y = startY; y <= endY; y++)
                    Positioned(
                      left: x * 256 - origin.dx,
                      top: y * 256 - origin.dy,
                      child: Image.network(
                        'https://tile.openstreetmap.org/$zoom/$x/$y.png',
                        headers: const {
                          'User-Agent':
                              'Pokam/0.1 (Kakkanad development preview)',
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
                  top: 4,
                  right: 4,
                  child: Column(
                    children: [
                      IconButton.filledTonal(
                        tooltip: tr(context, 'Zoom in', 'വലുതാക്കുക'),
                        onPressed: zoom == 16
                            ? null
                            : () => setState(() {
                                zoom++;
                                pan *= 2;
                              }),
                        icon: const Icon(Icons.add),
                      ),
                      IconButton.filledTonal(
                        tooltip: tr(context, 'Zoom out', 'ചെറുതാക്കുക'),
                        onPressed: zoom == 11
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
                    color: Colors.white,
                    child: InkWell(
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 3,
                        ),
                        child: Text(
                          '© OpenStreetMap contributors',
                          style: TextStyle(fontSize: 10),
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
