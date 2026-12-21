import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../core/area_map.dart';
import '../core/location_service.dart';
import '../core/ui.dart';

class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({
    super.key,
    this.initial,
    this.allowSkip = false,
    this.meetupSpots = false,
    this.titleEn = 'Choose location',
    this.titleMl = 'സ്ഥലം തിരഞ്ഞെടുക്കുക',
  });

  final LocationResult? initial;
  final bool allowSkip;
  final bool meetupSpots;
  final String titleEn;
  final String titleMl;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final search = TextEditingController();
  Timer? debounce;
  late LocationResult? selected = widget.initial;
  late MapPoint? center = widget.initial == null
      ? null
      : (lat: widget.initial!.lat, lng: widget.initial!.lng);
  List<LocationResult> suggestions = [];
  bool searching = false, locating = false, searchFailed = false;
  int searchRevision = 0, selectionRevision = 0;
  LocationFailure? failure;

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  void changed(String value) {
    debounce?.cancel();
    final revision = ++searchRevision;
    setState(() {
      suggestions = [];
      searchFailed = false;
      searching = value.trim().length >= 2;
    });
    if (!searching) return;
    debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final matches = await LocationService.instance.search(value);
        if (mounted && revision == searchRevision) {
          setState(() => suggestions = matches);
        }
      } catch (_) {
        if (mounted && revision == searchRevision) {
          setState(() => searchFailed = true);
        }
      } finally {
        if (mounted && revision == searchRevision) {
          setState(() => searching = false);
        }
      }
    });
  }

  void choose(LocationResult location, {bool recenter = true}) {
    debounce?.cancel();
    searchRevision++;
    setState(() {
      selected = location;
      if (recenter) center = (lat: location.lat, lng: location.lng);
      suggestions = [];
      searching = false;
      searchFailed = false;
      failure = null;
      search.clear();
    });
  }

  Future<void> locate() async {
    if (locating) return;
    final revision = ++selectionRevision;
    setState(() {
      locating = true;
      failure = null;
    });
    try {
      final result = await LocationService.instance.current();
      if (mounted && revision == selectionRevision) choose(result);
    } catch (error) {
      if (mounted && revision == selectionRevision) {
        setState(
          () => failure = error is LocationFailure
              ? error
              : LocationFailure.unavailable,
        );
      }
    } finally {
      if (mounted && revision == selectionRevision) {
        setState(() => locating = false);
      }
    }
  }

  Future<void> pin(MapPoint point) async {
    final revision = ++selectionRevision;
    setState(() {
      locating = true;
      failure = null;
      selected = null;
    });
    final result = await LocationService.instance.resolvePin(
      point.lat,
      point.lng,
    );
    if (mounted && revision == selectionRevision) {
      choose(result, recenter: false);
      setState(() => locating = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
        ScreenIntro(
          icon: Icons.explore_outlined,
          tone: mint,
          title: tr(context, 'Find your area', 'നിങ്ങളുടെ പ്രദേശം കണ്ടെത്തുക'),
          subtitle: tr(
            context,
            'Search for a place, use GPS, or tap the map.',
            'സ്ഥലം തിരയുക, ജിപിഎസ് ഉപയോഗിക്കുക അല്ലെങ്കിൽ മാപ്പിൽ തൊടുക.',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: search,
          onChanged: changed,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: tr(
              context,
              'Search city, area, or landmark',
              'നഗരം അല്ലെങ്കിൽ പ്രദേശം തിരയുക',
            ),
            suffixIcon: searching
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
        ),
        if (suggestions.isNotEmpty)
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final place in suggestions)
                  ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text(place.displayName),
                    onTap: () {
                      selectionRevision++;
                      locating = false;
                      choose(place);
                      FocusScope.of(context).unfocus();
                    },
                  ),
              ],
            ),
          ),
        if (!searching && suggestions.isEmpty && search.text.trim().length >= 2)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              searchFailed
                  ? tr(
                      context,
                      'Search is unavailable. Try GPS or drop a pin.',
                      'തിരയൽ ലഭ്യമല്ല. ജിപിഎസ് ഉപയോഗിക്കുക അല്ലെങ്കിൽ പിൻ ഇടുക.',
                    )
                  : tr(
                      context,
                      'No places match that search.',
                      'ചേരുന്ന സ്ഥലങ്ങളില്ല.',
                    ),
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: locating ? null : locate,
          icon: const Icon(Icons.my_location),
          label: Text(
            tr(context, 'Use my current location', 'എന്റെ ഇപ്പോഴത്തെ സ്ഥലം'),
          ),
        ),
        if (locating) const LinearProgressIndicator(),
        if (failure != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(switch (failure!) {
              LocationFailure.serviceOff => tr(
                context,
                'Turn on location services or choose a place manually.',
                'ലൊക്കേഷൻ സേവനങ്ങൾ ഓണാക്കുക അല്ലെങ്കിൽ സ്ഥലം തിരഞ്ഞെടുക്കുക.',
              ),
              LocationFailure.denied || LocationFailure.settings => tr(
                context,
                'Location permission is off. You can still search or drop a pin.',
                'ലൊക്കേഷൻ അനുമതിയില്ല. തിരയുകയോ പിൻ ഇടുകയോ ചെയ്യാം.',
              ),
              LocationFailure.unavailable => tr(
                context,
                'Could not get your location. Try again or choose a place manually.',
                'സ്ഥലം കണ്ടെത്താനായില്ല. വീണ്ടും ശ്രമിക്കുക അല്ലെങ്കിൽ സ്ഥലം തിരഞ്ഞെടുക്കുക.',
              ),
            }),
          ),
        if (!kIsWeb && failure == LocationFailure.settings)
          TextButton(
            onPressed: Geolocator.openAppSettings,
            child: Text(tr(context, 'Open app settings', 'ആപ്പ് ക്രമീകരണങ്ങൾ')),
          ),
        if (!kIsWeb && failure == LocationFailure.serviceOff)
          TextButton(
            onPressed: Geolocator.openLocationSettings,
            child: Text(
              tr(context, 'Open location settings', 'ലൊക്കേഷൻ ക്രമീകരണങ്ങൾ'),
            ),
          ),
        if (widget.meetupSpots &&
            search.text.isEmpty &&
            suggestions.isEmpty) ...[
          if (LocationService.instance.recentMeetupAreas.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final spot in LocationService.instance.recentMeetupAreas)
                  ActionChip(
                    avatar: const Icon(Icons.history, size: 17),
                    label: Text(spot.displayName),
                    onPressed: locating ? null : () => choose(spot),
                  ),
              ],
            ),
          if (center case final current?)
            Wrap(
              spacing: 6,
              children: [
                for (final spot in LocationService.instance.publicSpots(
                  current.lat,
                  current.lng,
                ))
                  ActionChip(
                    avatar: const Icon(Icons.place_outlined, size: 17),
                    label: Text(spot.displayName),
                    onPressed: locating ? null : () => choose(spot),
                  ),
              ],
            ),
        ],
        const SizedBox(height: 12),
        AreaMap(
          center: center,
          point: selected == null
              ? null
              : (lat: selected!.lat, lng: selected!.lng),
          select: pin,
        ),
        const SizedBox(height: 12),
        if (selected != null)
          Panel(
            child: Text(
              selected!.displayName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: selected == null || locating
              ? null
              : () {
                  if (widget.meetupSpots) {
                    LocationService.instance.rememberMeetupArea(selected!);
                  }
                  Navigator.pop(context, selected);
                },
          child: Text(tr(context, 'Confirm location', 'സ്ഥലം ഉറപ്പാക്കുക')),
        ),
      ],
    ),
  );
}
