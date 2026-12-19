import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/area_map.dart';
import '../core/ui.dart';
import '../data/repository.dart';

DateTime starts(PokamData plan) =>
    DateTime.parse(plan['starts_at'] as String).toLocal();

double distance(PokamData plan) {
  final lat = (plan['lat'] as num).toDouble();
  final lng = (plan['lng'] as num).toDouble();
  double rad(double degrees) => degrees * math.pi / 180;
  final a =
      math.pow(math.sin(rad(lat - kakkanadLat) / 2), 2) +
      math.cos(rad(kakkanadLat)) *
          math.cos(rad(lat)) *
          math.pow(math.sin(rad(lng - kakkanadLng) / 2), 2);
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
  });
  final PokamData home;
  final ValueChanged<PokamData> open;
  final ValueChanged<String> create;
  final ValueChanged<bool> availability;
  final Future<void> Function() refresh;

  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  String search = '', category = '', time = '';
  int radius = 5;
  bool map = false;
  final searchController = TextEditingController();

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final plans = rows(widget.home['plans']).where((plan) {
      final date = starts(plan);
      final key = plan['category'] as String;
      if (!date.isAfter(now) ||
          date.isAfter(now.add(const Duration(hours: 48))) ||
          plan['joined'] >= plan['max_spots'] ||
          (category.isNotEmpty && category != key)) {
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
          '${plan['title']} ${plan['area_name']} ${categories[key]!.$5}'
              .toLowerCase();
      return distance(plan) <= radius &&
          search
              .trim()
              .toLowerCase()
              .split(RegExp(r'\s+'))
              .every(text.contains);
    }).toList()..sort((a, b) => starts(a).compareTo(starts(b)));
    final until = DateTime.tryParse(widget.home['free_until'] as String? ?? '');
    final free = until?.isAfter(now) ?? false;

    return RefreshIndicator(
      onRefresh: widget.refresh,
      child: Content(
        children: [
          const HeroBanner(),
          const SizedBox(height: 16),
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
                'Try “chaya” or “kalikkan”',
                '“ചായ” അല്ലെങ്കിൽ “kalikkan” തിരയുക',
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
                    child: ChoiceChip(
                      showCheckmark: false,
                      selected: category == key,
                      avatar: key.isEmpty
                          ? null
                          : Icon(categories[key]!.$3, size: 16),
                      label: Text(
                        key.isEmpty
                            ? tr(context, 'All plans', 'എല്ലാം')
                            : categoryName(context, key),
                      ),
                      onSelected: (_) => setState(() => category = key),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Happening nearby', 'അടുത്തുള്ള പ്ലാനുകൾ'),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -.8,
                  ),
                ),
              ),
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
          Row(
            children: [
              PopupMenuButton<String>(
                initialValue: time,
                onSelected: (value) => setState(() => time = value),
                itemBuilder: (context) => [
                  for (final key in ['', 'now', 'today', 'tomorrow'])
                    PopupMenuItem(
                      value: key,
                      child: Text(timeLabel(context, key)),
                    ),
                ],
                child: _filter(
                  Icons.schedule_outlined,
                  timeLabel(context, time),
                ),
              ),
              const SizedBox(width: 16),
              PopupMenuButton<int>(
                initialValue: radius,
                onSelected: (value) => setState(() => radius = value),
                itemBuilder: (context) => [
                  for (final km in [1, 3, 5, 10])
                    PopupMenuItem(value: km, child: Text('$km km')),
                ],
                child: _filter(Icons.near_me_outlined, '$radius km'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (map) AreaMap(plans: plans, open: widget.open),
          if (!map)
            for (final plan in plans)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PlanCard(plan: plan, tap: () => widget.open(plan)),
              ),
          if (plans.isEmpty) ...[
            const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: SwitchListTile(
              secondary: const Icon(Icons.bolt_outlined, color: green),
              title: Text(
                tr(context, 'I’m free for 2 hours', 'രണ്ട് മണിക്കൂർ ഒഴിവുണ്ട്'),
              ),
              subtitle: free
                  ? Text(
                      '${tr(context, 'Available until', 'ലഭ്യമാണ്')} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(until!.toLocal()))}',
                    )
                  : null,
              value: free,
              onChanged: widget.availability,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filter(IconData icon, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: muted),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: muted, fontWeight: FontWeight.w600),
        ),
        const Icon(Icons.expand_more_rounded, size: 17, color: muted),
      ],
    ),
  );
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
  const PlanCard({super.key, required this.plan, required this.tap});
  final PokamData plan;
  final VoidCallback tap;
  @override
  Widget build(BuildContext context) {
    final key = plan['category'] as String;
    final cat = categories[key]!;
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
                        if (plan['women_only'] == true)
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
                          '${plan['joined']}/${plan['max_spots']} ${tr(context, 'joined', 'ചേർന്നു')}',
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
