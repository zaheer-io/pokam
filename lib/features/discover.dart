import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/area_map.dart';
import '../core/location_service.dart';
import '../core/ui.dart';
import '../data/repository.dart';

DateTime starts(PokamData plan) =>
    DateTime.parse(plan['starts_at'] as String).toLocal();

String meetupPhase(PokamData plan, DateTime now) {
  final state = plan['lifecycle_status'];
  if (plan['cancelled'] == true || state == 'cancelled') return 'cancelled';
  if (plan['completed_at'] != null || state == 'completed') return 'completed';
  final start = starts(plan);
  final duration = (plan['duration_minutes'] as int?) ?? 90;
  if (!start.add(Duration(minutes: duration)).isAfter(now)) return 'past';
  if (!start.isAfter(now)) return 'ongoing';
  if (plan['below_min'] == true && plan['member_status'] == 'host') {
    return 'waiting';
  }
  return 'upcoming';
}

Widget meetupBadge(BuildContext context, String phase) {
  final (label, ml, tone) = switch (phase) {
    'cancelled' => ('Cancelled', 'റദ്ദാക്കി', peach),
    'completed' => ('Completed', 'പൂർത്തിയായി', lilac),
    'past' => ('Ended', 'അവസാനിച്ചു', lilac),
    'ongoing' => ('Happening now', 'ഇപ്പോൾ നടക്കുന്നു', mint),
    'waiting' => (
      'Waiting for members',
      'അംഗങ്ങൾക്കായി കാത്തിരിക്കുന്നു',
      peach,
    ),
    _ => ('Upcoming', 'വരാനിരിക്കുന്നത്', lime),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: tone,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      tr(context, label, ml),
      style: const TextStyle(
        fontSize: 11,
        color: ink,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

String costLabel(BuildContext context, String? key) => switch (key) {
  'under_100' => tr(context, 'Under ₹100', '₹100-ൽ താഴെ'),
  '100_300' => '₹100–300',
  '300_plus' => '₹300+',
  _ => tr(context, 'Free', 'സൗജന്യം'),
};

double distance(
  PokamData plan, {
  required double fromLat,
  required double fromLng,
}) {
  final lat = (plan['lat'] as num).toDouble();
  final lng = (plan['lng'] as num).toDouble();
  double rad(double degrees) => degrees * math.pi / 180;
  final a =
      math.pow(math.sin(rad(lat - fromLat) / 2), 2) +
      math.cos(rad(fromLat)) *
          math.cos(rad(lat)) *
          math.pow(math.sin(rad(lng - fromLng) / 2), 2);
  return 12742 * math.asin(math.sqrt(a.clamp(0, 1)));
}

class Discover extends StatefulWidget {
  const Discover({
    super.key,
    required this.home,
    required this.open,
    required this.create,
    required this.availability,
    required this.refresh,
    required this.chooseLocation,
    this.openSmartAvailability,
  });
  final PokamData home;
  final ValueChanged<PokamData> open;
  final ValueChanged<String> create;
  final ValueChanged<bool> availability;
  final Future<void> Function() refresh;
  final VoidCallback? openSmartAvailability;
  final VoidCallback chooseLocation;

  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  String search = '', category = '', time = '';
  int radius = 5;
  bool map = false, freeOnly = false, womenOnly = false, showWider = false;
  final searchController = TextEditingController();

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final center = LocationResult.fromPayload(widget.home['user_location']);
    final filtered = rows(widget.home['plans']).where((plan) {
      final date = starts(plan);
      final key = plan['category'] as String;
      final isUnlimited = plan['capacity_unlimited'] == true;
      final isFull =
          !isUnlimited &&
          plan['max_spots'] != null &&
          plan['joined'] >= plan['max_spots'];
      if (!date.isAfter(now) ||
          plan['lifecycle_status'] == 'completed' ||
          plan['lifecycle_status'] == 'cancelled' ||
          isFull ||
          (category.isNotEmpty && category != key)) {
        return false;
      }
      if (freeOnly && (plan['estimated_cost'] ?? 'free') != 'free') {
        return false;
      }
      if (womenOnly && plan['women_only'] != true) {
        return false;
      }
      if (time == 'now' && date.difference(now) > const Duration(hours: 2)) {
        return false;
      }
      if (time == 'today' && !DateUtils.isSameDay(now, date)) return false;
      if (time == 'tomorrow' &&
          !DateUtils.isSameDay(now.add(const Duration(days: 1)), date)) {
        return false;
      }
      final text =
          '${plan['title']} ${plan['area_name']} ${plan['description'] ?? ''} ${categories[key]!.$5}'
              .toLowerCase();
      return search
          .trim()
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .every(text.contains);
    }).toList()..sort((a, b) => starts(a).compareTo(starts(b)));
    double km(PokamData plan) =>
        distance(plan, fromLat: center!.lat, fromLng: center.lng);
    final plans = center == null
        ? const <PokamData>[]
        : filtered.where((p) => km(p) <= radius).toList();
    final widerPlans = center == null || plans.isNotEmpty
        ? const <PokamData>[]
        : (filtered.where((p) => km(p) > radius && km(p) <= 25).toList()
            ..sort((a, b) => km(a).compareTo(km(b))));
    final until = DateTime.tryParse(widget.home['free_until'] as String? ?? '');
    final free = until?.isAfter(now) ?? false;

    final activeFilterCount =
        (time.isNotEmpty ? 1 : 0) +
        (radius != 5 ? 1 : 0) +
        (freeOnly ? 1 : 0) +
        (womenOnly ? 1 : 0);

    Future<void> openFilters() async {
      String draftTime = time;
      int draftRadius = radius;
      bool draftFree = freeOnly;
      bool draftWomen = womenOnly;
      final applied = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => StatefulBuilder(
          builder: (sheet, setSheet) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr(sheet, 'Filters', 'ഫിൽട്ടറുകൾ'),
                          style: Theme.of(sheet).textTheme.titleLarge,
                        ),
                      ),
                      TextButton(
                        onPressed: () => setSheet(() {
                          draftTime = '';
                          draftRadius = 5;
                          draftFree = false;
                          draftWomen = false;
                        }),
                        child: Text(tr(sheet, 'Reset', 'പുനഃസജ്ജമാക്കുക')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const SizedBox(height: 12),
                  Text(
                    tr(sheet, 'When', 'എപ്പോൾ'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final key in const ['', 'now', 'today', 'tomorrow'])
                        PokamChip(
                          selected: draftTime == key,
                          label: timeLabel(sheet, key),
                          onSelected: () => setSheet(() => draftTime = key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr(sheet, 'Distance', 'ദൂരം'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final km in const [1, 3, 5, 10])
                        PokamChip(
                          selected: draftRadius == km,
                          label: '$km km',
                          onSelected: () => setSheet(() => draftRadius = km),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: draftFree,
                    onChanged: (v) => setSheet(() => draftFree = v),
                    title: Text(tr(sheet, 'Free only', 'സൗജന്യം മാത്രം')),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: draftWomen,
                    onChanged: (v) => setSheet(() => draftWomen = v),
                    title: Text(tr(sheet, 'Women only', 'സ്ത്രീകൾക്ക് മാത്രം')),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.pop(sheet, true),
                    child: Text(tr(sheet, 'Show results', 'ഫലങ്ങൾ കാണിക്കുക')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      if (applied == true && mounted) {
        setState(() {
          time = draftTime;
          radius = draftRadius;
          freeOnly = draftFree;
          womenOnly = draftWomen;
        });
      }
    }

    return RefreshIndicator(
      displacement: 28,
      onRefresh: widget.refresh,
      child: Content(
        children: [
          PhotoBanner(
            title: tr(context, 'Free now? Pokam.', 'ഒഴിവുണ്ടോ? പോകാം.'),
            subtitle: free
                ? '${tr(context, 'Free until', 'ലഭ്യമാണ്')} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(until!.toLocal()))}'
                : tr(
                    context,
                    'Make a plan nearby.',
                    'അടുത്തൊരു പ്ലാൻ കണ്ടെത്തൂ.',
                  ),
            action: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: lime,
                foregroundColor: ink,
                minimumSize: const Size(48, 46),
                shape: const StadiumBorder(),
              ),
              onPressed:
                  widget.openSmartAvailability ??
                  () => widget.availability(!free),
              icon: const Icon(Icons.bolt_rounded, size: 19),
              label: Text(
                free
                    ? tr(
                        context,
                        'Manage availability',
                        'ലഭ്യത ക്രമീകരിക്കുക',
                      )
                    : tr(context, 'I’m free now', 'ഞാൻ ഇപ്പോൾ ഒഴിവാണ്'),
              ),
            ),
          ),
          if (free && until != null) ...[
            const SizedBox(height: 10),
            Builder(
              builder: (ctx) {
                final left = until.difference(now);
                final hrs = left.inHours;
                final mins = left.inMinutes.remainder(60);
                final remaining = hrs > 0 ? '${hrs}h ${mins}m' : '${mins}m';
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap:
                      widget.openSmartAvailability ??
                      () => widget.availability(false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: green,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: lime,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tr(
                              ctx,
                              'You’re live for $remaining · View matching plans',
                              '$remaining കൂടി സജീവം · യോജിക്കുന്ന പ്ലാനുകൾ കാണുക',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: lime,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: searchController,
            onChanged: (value) => setState(() => search = value),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded, color: muted),
              suffixIcon: search.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        searchController.clear();
                        setState(() => search = '');
                      },
                      tooltip: tr(context, 'Clear search', 'തിരയൽ മായ്ക്കുക'),
                      icon: const Icon(Icons.close),
                    ),
              hintText: tr(
                context,
                'Search plans or areas (e.g. chaya)',
                'പ്ലാനുകൾ അല്ലെങ്കിൽ പ്രദേശങ്ങൾ തിരയുക',
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final key in ['', ...categories.keys])
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: PokamChip(
                      selected: category == key,
                      icon: key.isEmpty ? null : categories[key]!.$3,
                      label: key.isEmpty
                          ? tr(context, 'All', 'എല്ലാം')
                          : categoryName(context, key),
                      onSelected: () => setState(() => category = key),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Nearby plans', 'അടുത്തുള്ള പ്ലാനുകൾ'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              OutlinedButton.icon(
                onPressed: openFilters,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: Text(
                  activeFilterCount > 0
                      ? '${tr(context, 'Filters', 'ഫിൽട്ടർ')} ($activeFilterCount)'
                      : tr(context, 'Filters', 'ഫിൽട്ടർ'),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: lime,
                  foregroundColor: ink,
                ),
                tooltip: map
                    ? tr(context, 'List view', 'ലിസ്റ്റ്')
                    : tr(context, 'Map view', 'മാപ്പ്'),
                onPressed: () => setState(() => map = !map),
                icon: Icon(
                  map ? Icons.view_agenda_outlined : Icons.map_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${timeLabel(context, time)} · $radius km ${tr(context, 'from', 'നിന്ന്')} ${center?.displayName ?? tr(context, 'selected area', 'തിരഞ്ഞെടുത്ത പ്രദേശം')}'
                  '${freeOnly ? ' · ${tr(context, 'Free', 'സൗജന്യം')}' : ''}'
                  '${womenOnly ? ' · ${tr(context, 'Women only', 'സ്ത്രീകൾക്ക്')}' : ''}',
                  style: const TextStyle(fontSize: 13, color: muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (activeFilterCount > 0 ||
                  category.isNotEmpty ||
                  search.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    category = '';
                    time = '';
                    radius = 5;
                    freeOnly = false;
                    womenOnly = false;
                    search = '';
                    searchController.clear();
                  }),
                  child: Text(tr(context, 'Clear', 'മായ്ക്കുക')),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (map && center != null) ...[
            AreaMap(
              plans: plans,
              open: widget.open,
              center: (lat: center.lat, lng: center.lng),
            ),
            const SizedBox(height: 4),
            const Text(
              '© OpenStreetMap contributors · Approximate pins only',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
          if (!map && center != null)
            for (final plan in plans)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PlanCard(
                  plan: plan,
                  fromLat: center.lat,
                  fromLng: center.lng,
                  tap: () => widget.open(plan),
                ),
              ),
          if (center == null) ...[
            ScreenIntro(
              icon: Icons.location_searching,
              title: tr(
                context,
                'Choose an area first',
                'ആദ്യം പ്രദേശം തിരഞ്ഞെടുക്കുക',
              ),
              subtitle: tr(
                context,
                'Set your area to see nearby plans.',
                'അടുത്തുള്ള പ്ലാനുകൾ കാണാൻ പ്രദേശം തിരഞ്ഞെടുക്കുക.',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: widget.chooseLocation,
              icon: const Icon(Icons.place_outlined),
              label: Text(
                tr(context, 'Set discovery area', 'പ്രദേശം തിരഞ്ഞെടുക്കുക'),
              ),
            ),
          ] else if (plans.isEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 26, 18, 22),
              decoration: BoxDecoration(
                color: mint,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/pokam/empty_nearby.png',
                    width: 220,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr(context, 'It’s quiet here', 'ഇവിടെ ഇപ്പോൾ പ്ലാനുകളില്ല'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: displayFont,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      context,
                      'Start a plan with one of these ideas.',
                      'ഈ ആശയങ്ങളിൽ നിന്ന് ഒരു പ്ലാൻ തുടങ്ങുക.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13.5, color: muted),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final key in ['chai', 'beach', 'study'])
                        ActionChip(
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: line),
                          shape: const StadiumBorder(),
                          label: Text(
                            templateTitle(context, key),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                          onPressed: () => widget.create(key),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (widerPlans.isNotEmpty) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: Icon(showWider ? Icons.expand_less : Icons.expand_more),
                onPressed: () => setState(() => showWider = !showWider),
                label: Text(
                  showWider
                      ? tr(
                          context,
                          'Hide farther plans',
                          'ദൂരെയുള്ള പ്ലാനുകൾ മറയ്ക്കുക',
                        )
                      : tr(
                          context,
                          'Show plans within 25 km',
                          '25 കി.മീ. വരെയുള്ള പ്ലാനുകൾ കാണുക',
                        ),
                ),
              ),
              if (showWider) ...[
                const SizedBox(height: 8),
                for (final plan in widerPlans.take(6))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: PlanCard(
                      plan: plan,
                      fromLat: center.lat,
                      fromLng: center.lng,
                      tap: () => widget.open(plan),
                    ),
                  ),
              ],
            ],
          ],
        ],
      ),
    );
  }
}

String timeLabel(BuildContext context, String key) => switch (key) {
  'now' => tr(context, 'Now', 'ഇപ്പോൾ'),
  'today' => tr(context, 'Today', 'ഇന്ന്'),
  'tomorrow' => tr(context, 'Tomorrow', 'നാളെ'),
  _ => tr(context, 'Any time', 'എപ്പോൾ വേണമെങ്കിലും'),
};

String templateTitle(BuildContext context, String key) => switch (key) {
  'chai' => tr(context, 'Chai now', 'ഇപ്പോൾ ഒരു ചായ'),
  'beach' => tr(context, 'Walk at the beach', 'കടൽത്തീരത്ത് നടക്കാം'),
  _ => tr(context, 'Study session', 'ഒരുമിച്ച് പഠിക്കാം'),
};

class PlanCard extends StatelessWidget {
  const PlanCard({
    super.key,
    required this.plan,
    required this.tap,
    this.fromLat,
    this.fromLng,
  });
  final PokamData plan;
  final VoidCallback tap;
  final double? fromLat;
  final double? fromLng;
  @override
  @override
  Widget build(BuildContext context) {
    final key = plan['category'] as String;
    final cat = categories[key]!;
    final phase = meetupPhase(plan, DateTime.now());
    final start = starts(plan);
    final diff = start.difference(DateTime.now());
    final startingSoon = !diff.isNegative && diff.inMinutes <= 120;
    final km = fromLat != null && fromLng != null
        ? distance(plan, fromLat: fromLat!, fromLng: fromLng!)
        : null;
    final isUnlimited = plan['capacity_unlimited'] == true;
    final joined = (plan['joined'] as int?) ?? 0;
    final maxSpots = (plan['max_spots'] as int?) ?? 0;
    final fillRatio = !isUnlimited && maxSpots > 0
        ? (joined / maxSpots).clamp(0.0, 1.0)
        : 0.0;
    final hostName = (plan['host_name'] as String?) ?? '';
    final hostFirst = hostName.trim().split(RegExp(r'\s+')).first;
    final hostInitial = hostFirst.isEmpty ? 'P' : hostFirst[0].toUpperCase();
    final status = plan['member_status'];
    final approval =
        plan['plan_type'] == 'closed' || plan['join_mode'] == 'approval';
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top row: category pill on left, time badge + distance on right
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cat.$4,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(cat.$3, size: 13, color: ink),
                          const SizedBox(width: 4),
                          Text(
                            categoryName(context, key),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (phase != 'upcoming')
                          meetupBadge(context, phase)
                        else if (startingSoon)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: green,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              diff.inMinutes < 60
                                  ? tr(
                                      context,
                                      'In ${diff.inMinutes.clamp(1, 59)}m',
                                      '${diff.inMinutes.clamp(1, 59)} മി.',
                                    )
                                  : tr(
                                      context,
                                      'In ${diff.inHours}h',
                                      '${diff.inHours} മണി.',
                                    ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: lime,
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: Text(
                              planTime(context, start),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: muted,
                              ),
                            ),
                          ),
                        if (km != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            '· ${km.toStringAsFixed(1)} km',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: green,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Middle: bold title + short area
                Text(
                  plan['title'] as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: displayFont,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.place_outlined, size: 14, color: muted),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        formatShortArea(plan['area_name'] as String? ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                if (approval ||
                    status == 'requested' ||
                    plan['invited'] == true ||
                    plan['women_only'] == true ||
                    plan['eligibility'] == 'women_only') ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (plan['invited'] == true)
                        _tag(tr(context, 'Invited', 'ക്ഷണം ലഭിച്ചു'), lime)
                      else if (status == 'requested')
                        _tag(
                          tr(context, 'Request pending', 'കാത്തിരിക്കുന്നു'),
                          peach,
                        )
                      else if (approval)
                        _tag(
                          tr(context, 'Host approval', 'അംഗീകാരം വേണം'),
                          mint,
                        ),
                      if (plan['women_only'] == true ||
                          plan['eligibility'] == 'women_only')
                        _tag(
                          tr(context, 'Women only', 'സ്ത്രീകൾക്ക് മാത്രം'),
                          lilac,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                const Divider(height: 1, color: line),
                const SizedBox(height: 9),
                // Bottom row: host mini-badge on left, capacity + cost on right
                Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: mint,
                      child: Text(
                        hostInitial,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: green,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        hostFirst.isEmpty
                            ? tr(context, 'Host', 'ഹോസ്റ്റ്')
                            : hostFirst,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: plan['score'] != null ? mint : lilac,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        plan['score'] != null
                            ? '${plan['score']}%'
                            : tr(context, 'New', 'പുതിയത്'),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: plan['score'] != null ? green : ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 6,
                            runSpacing: 2,
                            children: [
                              Text(
                                isUnlimited
                                    ? '$joined ${tr(context, 'going', 'പേർ')}'
                                    : tr(
                                        context,
                                        '$joined of $maxSpots joined',
                                        '$maxSpots ൽ $joined പേർ ചേർന്നു',
                                      ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              Text(
                                costLabel(
                                  context,
                                  plan['estimated_cost'] as String?,
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                          if (!isUnlimited && maxSpots > 0) ...[
                            const SizedBox(height: 3),
                            SizedBox(
                              width: 64,
                              height: 3,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: fillRatio,
                                  backgroundColor: line,
                                  color: fillRatio >= 0.8 ? danger : green,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tag(String label, Color tone) => DecoratedBox(
    decoration: BoxDecoration(
      color: tone,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        label,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
