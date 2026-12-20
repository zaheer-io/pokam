import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/area_map.dart';
import '../core/location_service.dart';
import '../core/ui.dart';

/// Interactive OSM location picker supporting search autocomplete,
/// manual pin placement, recenter, and skip/manual fallback.
class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({
    super.key,
    this.initial,
    this.allowSkip = false,
    this.titleEn = 'Choose location',
    this.titleMl = 'സ്ഥലം തിരഞ്ഞെടുക്കുക',
  });

  final LocationResult? initial;
  final bool allowSkip;
  final String titleEn;
  final String titleMl;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final searchCtrl = TextEditingController();
  Timer? debounce;
  late LocationResult selected =
      widget.initial ?? LocationService.instance.quickLocalSearch('').first;
  List<LocationResult> suggestions = [];
  bool searching = false;

  @override
  void initState() {
    super.initState();
    suggestions = LocationService.instance.quickLocalSearch('');
  }

  @override
  void dispose() {
    debounce?.cancel();
    searchCtrl.dispose();
    super.dispose();
  }

  void onSearchChanged(String value) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () async {
      setState(() => searching = true);
      final found = await LocationService.instance.search(value);
      if (!mounted) return;
      setState(() {
        suggestions = found;
        searching = false;
      });
    });
  }

  void pickResult(LocationResult res) {
    setState(() {
      selected = res;
      searchCtrl.text = res.displayName;
      suggestions = [];
    });
  }

  void useCurrentLocationInfo() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            context,
            'GPS permission plugin is optional — tap or search any place on the map to set your location.',
            'മാപ്പിൽ തൊടുകയോ തിരയുകയോ ചെയ്ത് നിങ്ങളുടെ സ്ഥലം തിരഞ്ഞെടുക്കുക.',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SecondaryAppBar(
        title: tr(context, widget.titleEn, widget.titleMl),
        actions: [
          if (widget.allowSkip)
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr(context, 'Skip', 'ഒഴിവാക്കുക')),
            ),
        ],
      ),
      body: Content(
        children: [
          TextField(
            controller: searchCtrl,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        searchCtrl.clear();
                        setState(
                          () => suggestions = LocationService.instance
                              .quickLocalSearch(''),
                        );
                      },
                      icon: const Icon(Icons.close),
                    ),
              hintText: tr(
                context,
                'Search cafe, landmark, or area',
                'കഫേ, സ്ഥലം, അല്ലെങ്കിൽ പ്രദേശം തിരയുക',
              ),
            ),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Panel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final s in suggestions.take(5))
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.place_outlined,
                        color: green,
                        size: 20,
                      ),
                      title: Text(s.displayName),
                      subtitle: Text('${s.city}, ${s.state}'),
                      onTap: () => pickResult(s),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: useCurrentLocationInfo,
                  icon: const Icon(Icons.my_location_outlined, size: 18),
                  label: Text(
                    tr(
                      context,
                      'Use my current location',
                      'എന്റെ ഇപ്പോഴത്തെ സ്ഥലം',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: tr(context, 'Recenter', 'കേന്ദ്രത്തിലേക്ക്'),
                onPressed: () => setState(
                  () => selected = LocationService.instance
                      .quickLocalSearch('kakkanad')
                      .first,
                ),
                icon: const Icon(Icons.center_focus_strong_outlined),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AreaMap(
            point: (lat: selected.lat, lng: selected.lng),
            select: (pt) => setState(
              () => selected = LocationService.instance.reverseLocal(
                pt.lat,
                pt.lng,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selected.displayName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${selected.locality.isNotEmpty ? '${selected.locality}, ' : ''}${selected.city}, ${selected.state}, ${selected.country}',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    context,
                    'Tap the map to adjust your pin. Exact personal locations are never shared publicly.',
                    'പിൻ മാറ്റാൻ മാപ്പിൽ തൊടുക. കൃത്യമായ സ്വകാര്യ സ്ഥലം പൊതുവായി പങ്കിടില്ല.',
                  ),
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => Navigator.pop(context, selected),
            child: Text(
              tr(context, 'Confirm location', 'സ്ഥലം ഉറപ്പാക്കുക'),
            ),
          ),
        ],
      ),
    );
  }
}
