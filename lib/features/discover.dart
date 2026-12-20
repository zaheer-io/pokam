import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/area_map.dart';
import '../core/ui.dart';
import '../data/repository.dart';

DateTime starts(PokamData plan) =>
    DateTime.parse(plan['starts_at'] as String).toLocal();

const areaPresets = <String, ({String en, String ml, double lat, double lng})>{
  'kakkanad': (
    en: 'Kakkanad',
    ml: 'കാക്കനാട്',
    lat: kakkanadLat,
    lng: kakkanadLng,
  ),
  'edappally': (en: 'Edappally', ml: 'ഇടപ്പള്ളി', lat: 10.0261, lng: 76.3085),
  'thrikkakara': (
    en: 'Thrikkakara',
    ml: 'തൃക്കാക്കര',
    lat: 10.0320,
    lng: 76.3270,
  ),
  'vazhakkala': (en: 'Vazhakkala', ml: 'വാഴക്കാല', lat: 10.0085, lng: 76.3280),
  'kaloor': (en: 'Kaloor', ml: 'കലൂർ', lat: 9.9946, lng: 76.2921),
  'marine_drive': (
    en: 'Marine Drive',
    ml: 'മറൈൻ ഡ്രൈവ്',
    lat: 9.9816,
    lng: 76.2756,
  ),
  'fort_kochi': (en: 'Fort Kochi', ml: 'ഫോർട്ട് കൊച്ചി', lat: 9.9658, lng: 76.2421),
  'aluva': (en: 'Aluva', ml: 'ആലുവ', lat: 10.1004, lng: 76.3570),
};

String costLabel(BuildContext context, String? key) => switch (key) {
  'under_100' => tr(context, 'Under ₹100', '₹100-ൽ താഴെ'),
  '100_300' => '₹100–300',
  '300_plus' => '₹300+',
  _ => tr(context, 'Free', 'സൗജന്യം'),
};

double distance(
  PokamData plan, {
  double fromLat = kakkanadLat,
  double fromLng = kakkanadLng,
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
    this.openSmartAvailability,
  });
  final PokamData home;
  final ValueChanged<PokamData> open;
  final ValueChanged<String> create;
  final ValueChanged<bool> availability;
  final Future<void> Function() refresh;
  final VoidCallback? openSmartAvailability;

  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  String search = '', category = '', time = '', selectedArea = 'kakkanad';
  int radius = 5;
  bool map = false, freeOnly = false, womenOnly = false;
  final searchController = TextEditingController();

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final center = areaPresets[selectedArea] ?? areaPresets['kakkanad']!;
    final plans = rows(widget.home['plans']).where((plan) {
      final date = starts(plan);
      final key = plan['category'] as String;
      final isUnlimited = plan['capacity_unlimited'] == true;
      final isFull =
          !isUnlimited &&
          plan['max_spots'] != null &&
          plan['joined'] >= plan['max_spots'];
      if (!date.isAfter(now) ||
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
      return distance(plan, fromLat: center.lat, fromLng: center.lng) <=
              radius &&
          search
              .trim()
              .toLowerCase()
              .split(RegExp(r'\s+'))
              .every(text.contains);
    }).toList()..sort((a, b) => starts(a).compareTo(starts(b)));
    final until = DateTime.tryParse(widget.home['free_until'] as String? ?? '');
    final free = until?.isAfter(now) ?? false;

    final activeFilterCount =
        (time.isNotEmpty ? 1 : 0) +
        (radius != 5 ? 1 : 0) +
        (freeOnly ? 1 : 0) +
        (womenOnly ? 1 : 0) +
        (selectedArea != 'kakkanad' ? 1 : 0);

    Future<void> openFilters() async {
      String draftArea = selectedArea;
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
                          draftArea = 'kakkanad';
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
                  DropdownButtonFormField<String>(
                    initialValue: draftArea,
                    decoration: InputDecoration(
                      labelText: tr(sheet, 'Search area', 'പ്രദേശം'),
                    ),
                    items: [
                      for (final entry in areaPresets.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(tr(sheet, entry.value.en, entry.value.ml)),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setSheet(() => draftArea = v);
                    },
                  ),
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
                        ChoiceChip(
                          showCheckmark: false,
                          selected: draftTime == key,
                          label: Text(timeLabel(sheet, key)),
                          onSelected: (_) => setSheet(() => draftTime = key),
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
                        ChoiceChip(
                          showCheckmark: false,
                          selected: draftRadius == km,
                          label: Text('$km km'),
                          onSelected: (_) => setSheet(() => draftRadius = km),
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
          selectedArea = draftArea;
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
          // Single compact availability row so first plan appears above the fold.
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                Icon(
                  free ? Icons.bolt_rounded : Icons.bolt_outlined,
                  color: green,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    free
                        ? '${tr(context, 'Free until', 'ലഭ്യമാണ്')} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(until!.toLocal()))}'
                        : tr(context, 'Free for 2 hours?', '2 മണിക്കൂർ ഒഴിവുണ്ടോ?'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.openSmartAvailability ??
                      () => widget.availability(!free),
                  child: Text(
                    free
                        ? tr(context, 'Manage', 'ക്രമീകരിക്കുക')
                        : tr(context, 'Set', 'സെറ്റ് ചെയ്യുക'),
                  ),
                ),
              ],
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
                    child: ChoiceChip(
                      showCheckmark: false,
                      selected: category == key,
                      avatar: key.isEmpty
                          ? null
                          : Icon(categories[key]!.$3, size: 16),
                      label: Text(
                        key.isEmpty
                            ? tr(context, 'All', 'എല്ലാം')
                            : categoryName(context, key),
                      ),
                      onSelected: (_) => setState(() => category = key),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Nearby plans', 'അടുത്തുള്ള പ്ലാനുകൾ'),
                  style: Theme.of(context).textTheme.titleLarge,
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
              IconButton.filledTonal(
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
                  '${timeLabel(context, time)} · $radius km ${tr(context, 'from', 'നിന്ന്')} ${tr(context, center.en, center.ml)}'
                  '${freeOnly ? ' · ${tr(context, 'Free', 'സൗജന്യം')}' : ''}'
                  '${womenOnly ? ' · ${tr(context, 'Women only', 'സ്ത്രീകൾക്ക്')}' : ''}',
                  style: const TextStyle(fontSize: 13, color: muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (activeFilterCount > 0 || category.isNotEmpty || search.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    selectedArea = 'kakkanad';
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
          if (map) ...[
            AreaMap(plans: plans, open: widget.open),
            const SizedBox(height: 4),
            const Text(
              '© OpenStreetMap contributors · Approximate pins only',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
          if (!map)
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
          if (plans.isEmpty) ...[
            const SizedBox(height: 8),
            const HeroBanner(),
            const SizedBox(height: 12),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.explore_outlined, color: green, size: 30),
                  const SizedBox(height: 8),
                  Text(
                    tr(context, 'It’s quiet here', 'ഇവിടെ ഇപ്പോൾ പ്ലാനുകളില്ല'),
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    tr(
                      context,
                      'Start a plan with one of these ideas.',
                      'ഈ ആശയങ്ങളിൽ നിന്ന് ഒരു പ്ലാൻ തുടങ്ങുക.',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final key in ['chai', 'beach', 'study'])
                        ActionChip(
                          label: Text(templateTitle(context, key)),
                          onPressed: () => widget.create(key),
                        ),
                    ],
                  ),
                ],
              ),
            ),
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
    this.fromLat = kakkanadLat,
    this.fromLng = kakkanadLng,
  });
  final PokamData plan;
  final VoidCallback tap;
  final double fromLat;
  final double fromLng;
  @override
  Widget build(BuildContext context) {
    final key = plan['category'] as String;
    final cat = categories[key]!;
    final km = distance(plan, fromLat: fromLat, fromLng: fromLng);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 60,
                height: 65,
                decoration: BoxDecoration(
                  color: cat.$4,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(cat.$3, size: 29, color: ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 7,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          categoryName(context, key).toUpperCase(),
                          style: const TextStyle(
                            fontSize: 10,
                            letterSpacing: .9,
                            fontWeight: FontWeight.w900,
                            color: green,
                          ),
                        ),
                        Text(
                          (plan['plan_type'] == 'closed' ||
                                  plan['join_mode'] == 'approval')
                              ? tr(context, 'Approval required', 'അംഗീകാരം വേണം')
                              : tr(context, 'Open plan', 'ഓപ്പൺ'),
                          style: const TextStyle(
                            fontSize: 11,
                            color: green,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (plan['women_only'] == true ||
                            plan['eligibility'] == 'women_only')
                          Text(
                            tr(context, 'Women only', 'സ്ത്രീകൾക്ക് മാത്രം'),
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xff65488b),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        if (plan['invited'] == true)
                          Text(
                            tr(context, 'Invited', 'ക്ഷണം ലഭിച്ചു'),
                            style: const TextStyle(fontSize: 10, color: green),
                          ),
                        if (plan['member_status'] == 'requested')
                          Text(
                            tr(context, 'Pending', 'കാത്തിരിക്കുന്നു'),
                            style: const TextStyle(fontSize: 10, color: muted),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      plan['title'] as String,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${plan['area_name']} · ${planTime(context, starts(plan))}',
                      style: const TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        _meta(
                          Icons.group_outlined,
                          plan['capacity_unlimited'] == true
                              ? '${plan['joined']} ${tr(context, 'joined · Unlimited', 'ചേർന്നു · പരിധിയില്ല')}'
                              : '${plan['joined']} ${tr(context, 'of', '/')} ${plan['max_spots']} ${tr(context, 'joined', 'ചേർന്നു')}',
                        ),
                        _meta(
                          Icons.payments_outlined,
                          costLabel(context, plan['estimated_cost'] as String?),
                        ),
                        _meta(
                          Icons.near_me_outlined,
                          '${tr(context, 'About', 'ഏകദേശം')} ${km.toStringAsFixed(1)} km',
                        ),
                        if (plan['score'] != null)
                          _meta(
                            Icons.verified_outlined,
                            '${plan['score']}% ${tr(context, 'show-up', 'ഹാജർ')}',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 21),
                child: Icon(Icons.chevron_right_rounded, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _meta(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: green),
      const SizedBox(width: 4),
      Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          color: muted,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}
